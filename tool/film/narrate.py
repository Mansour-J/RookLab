"""Speaks the text of the film, narration.json, and writes tool/film/voice.

    python tool/film/narrate.py QWEN WHISPER [line...]

QWEN and WHISPER are the folders of the models that README.md names. Without the names of some lines this speaks
all of them, which takes a while.

The voice is that of voice/sample.opus. It does not always find the right tone, so it says each line three times,
and this keeps the one that is closest to the text and sounds best by measurement. Listen to what comes out:
a measurement does not hear everything.
"""

import difflib
import json
import pathlib
import re
import subprocess
import sys
import tempfile

import librosa
import numpy as np
import soundfile
import torch
from faster_whisper import WhisperModel
from qwen_tts import Qwen3TTSModel
from speechmos import dnsmos

FILM = pathlib.Path(__file__).resolve().parent
VOICE = FILM / 'voice'
TRIES = 3
# So many lines at once are quicker, and still fit into the memory.
BATCH = 7
# What Whisper and DNSMOS listen to.
RATE = 16000
# A graphics card with 11 GB is enough for a batch.
DEVICE = 'cuda' if torch.cuda.is_available() else 'cpu'


def spoken(line):
    """The text as the voice needs it. Some names are written differently, so that they sound right."""
    return line.get('say', line['text'])


def plain(word):
    return re.sub('[^a-z0-9]', '', word.lower())


def speak(model, sample, lines):
    """Says every line TRIES times: pairs of the line and its sound."""
    prompt = Qwen3TTSModel.from_pretrained(model, device_map=DEVICE, dtype=torch.float32)
    voice = prompt.create_voice_clone_prompt(ref_audio=str(VOICE / 'sample.opus'), ref_text=sample)
    # Lines of about the same length together, because the longest decides how long a batch takes.
    lines = sorted(lines, key=lambda line: len(spoken(line)))
    for seed in range(1, TRIES + 1):
        for start in range(0, len(lines), BATCH):
            batch = lines[start : start + BATCH]
            torch.manual_seed(seed * 1000 + start)
            sounds, rate = prompt.generate_voice_clone(
                text=[spoken(line) for line in batch],
                language=['English'] * len(batch),
                voice_clone_prompt=voice,
                max_new_tokens=220,
            )
            yield from ((line, sound, rate) for line, sound in zip(batch, sounds))


def listen(whisper, line, sound, rate):
    """How good it is, and when which word was heard."""
    sound = librosa.resample(sound.astype('float32'), orig_sr=rate, target_sr=RATE)
    segments, _ = whisper.transcribe(
        sound, word_timestamps=True, initial_prompt='RookLab, Lichess, Chess.com, Maia, Stockfish, Capablanca, Turing.'
    )
    heard = [(word.word.strip(), round(word.start, 2), round(word.end, 2)) for part in segments for word in part.words]
    same = difflib.SequenceMatcher(
        None, [plain(word) for word in spoken(line).split()], [plain(word) for word, _, _ in heard]
    ).ratio()
    # DNSMOS wants at least nine seconds.
    quality = dnsmos.run(np.pad(sound, (0, max(0, 9 * RATE - len(sound)))), RATE)
    return same, quality['p808_mos'] + quality['ovrl_mos'] / 2, heard


def timed(line, heard):
    """The words as they are written, at the times at which something like them was heard."""
    words = spoken(line).split()
    times = [None] * len(words)
    matcher = difflib.SequenceMatcher(
        None, [plain(word) for word in words], [plain(word) for word, _, _ in heard], autojunk=False
    )
    for kind, first, last, start, end in matcher.get_opcodes():
        if start == end:
            continue
        begin, length = heard[start][1], heard[end - 1][2] - heard[start][1]
        for index in range(first, last):
            if kind == 'equal':
                times[index] = heard[start + index - first][1:]
            else:
                part = length / (last - first)
                times[index] = (
                    round(begin + part * (index - first), 2),
                    round(begin + part * (index - first + 1), 2),
                )
    for index, time in enumerate(times):
        if time is None:
            before = times[index - 1][1] if index else 0
            times[index] = (before, before)
    return [[word, *time] for word, time in zip(words, times)]


def main():
    qwen, whisper, *names = sys.argv[1:]
    narration = json.loads((FILM / 'narration.json').read_text())
    lines = [line for line in narration['lines'] if not names or line['id'] in names]
    listener = WhisperModel(whisper, device='cpu', compute_type='int8')

    best = {}
    for line, sound, rate in speak(qwen, narration['voice']['sample'], lines):
        same, quality, heard = listen(listener, line, sound, rate)
        print(f'{line["id"]:10} {len(sound) / rate:5.2f} s  same {same:.2f}  quality {quality:.2f}', flush=True)
        # A word that is wrong is worse than any tone.
        score = (round(same, 1), quality)
        if line['id'] not in best or score > best[line['id']][0]:
            best[line['id']] = score, sound, rate, heard

    known = VOICE / 'voice.json'
    voice = json.loads(known.read_text()) if known.exists() else {}
    for line in lines:
        _, sound, rate, heard = best[line['id']]
        # Not one temporary file, because Windows lets nobody else read that while it is open.
        with tempfile.TemporaryDirectory() as folder:
            sound_file = pathlib.Path(folder) / 'line.wav'
            soundfile.write(sound_file, sound, rate)
            subprocess.run(
                ['ffmpeg', '-y', '-loglevel', 'error', '-i', sound_file, '-c:a', 'libopus', '-b:a', '64k']
                + [VOICE / f'{line["id"]}.opus'],
                check=True,
            )
        voice[line['id']] = {
            'file': f'{line["id"]}.opus',
            'at': line['at'],
            'seconds': round(len(sound) / rate, 2),
            'text': line['text'],
            'words': timed(line, heard),
        }

    # A line can begin at another time and still sound the same.
    for line in narration['lines']:
        if line['id'] in voice:
            voice[line['id']]['at'] = line['at']

    # In the order of the film, and with one line for each value.
    order = [line['id'] for line in narration['lines'] if line['id'] in voice]
    known.write_text(
        '{\n'
        + ',\n'.join(
            f'  "{name}": {{\n'
            + ',\n'.join(f'    "{key}": {json.dumps(value, ensure_ascii=False)}' for key, value in voice[name].items())
            + '\n  }'
            for name in order
        )
        + '\n}\n'
    )
    for name, following in zip(order, order[1:]):
        space = voice[following]['at'] - voice[name]['at'] - voice[name]['seconds']
        if space < 0:
            print(f'{name} is {-space:.1f} s too long: {following} begins before it ends.')


if __name__ == '__main__':
    main()
