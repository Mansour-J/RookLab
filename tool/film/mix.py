"""Puts the voice, the music and the sounds of the app together: build/film/sound.wav. And writes the captions,
site/film/captions.vtt, because this knows when what is said.

    python tool/film/mix.py MUSIC        MUSIC is the recording that README.md names
    python tool/film/mix.py MUSIC play   the film that stage/films/play.js makes: build/film/play/sound.wav

Needs numpy, scipy, soundfile and pyloudnorm. The voice is that of tool/film/voice, and the sounds are where
render.mjs --sounds has found them.
"""

import json
import pathlib
import re
import sys

import numpy as np
import pyloudnorm
import soundfile
from scipy.ndimage import minimum_filter1d
from scipy.signal import butter, resample_poly, sosfiltfilt

ROOT = pathlib.Path(__file__).resolve().parents[2]
RATE = 48000

# When the film begins, in the recording.
MUSIC_START = 0.6
# After its last chord one hears the room, so the recording ends before that.
MUSIC_END = 156.0

# In LUFS, and the voice in decibels above it.
VOICE = -16.5
MUSIC = -21.0
MUSIC_UNDER_VOICE = -9.0
SOUNDS_UNDER_VOICE = -3.0
FILM = -16.0
PEAK = -1.2


def read(path):
    """A sound with two channels, in our rate."""
    data, rate = soundfile.read(path, always_2d=True)
    divisor = np.gcd(rate, RATE)
    data = resample_poly(data, RATE // divisor, rate // divisor, axis=0) if rate != RATE else data
    return np.repeat(data, 2, axis=1) if data.shape[1] == 1 else data


def amplitude(decibels):
    return 10 ** (np.asarray(decibels) / 20)


def loudness(data):
    return pyloudnorm.Meter(RATE).integrated_loudness(data)


def without_rumble(data, frequency):
    return sosfiltfilt(butter(2, frequency, 'highpass', fs=RATE, output='sos'), data, axis=0)


def smooth(values, seconds):
    """The mean of what is around each value."""
    window = np.hanning(int(seconds * RATE) | 1)
    padded = np.pad(values, len(window) // 2, mode='edge')
    size = 1 << int(np.ceil(np.log2(len(padded) + len(window))))
    product = np.fft.irfft(np.fft.rfft(padded, size) * np.fft.rfft(window / window.sum(), size), size)
    return product[len(window) - 1 : len(window) - 1 + len(values)]


def even(data):
    """Brings the loud and the quiet words of the voice a little closer together."""
    level = 10 * np.log10(np.maximum(smooth((data**2).mean(axis=1), 0.12), 1e-9))
    middle = np.percentile(level[level > level.max() - 25], 60)
    change = np.where(level > middle, (middle - level) * 0.4, np.minimum((middle - level) * 0.25, 3))
    return data * amplitude(smooth(change, 0.08))[:, None]


def limited(data):
    """Keeps the peaks, also those between the samples, below PEAK."""
    peaks = np.abs(resample_poly(data, 4, 1, axis=0)).max(axis=1).reshape(-1, 4).max(axis=1)
    gain = np.minimum(1, amplitude(PEAK) / np.maximum(peaks, 1e-9))
    width = int(0.006 * RATE) | 1
    return data * smooth(minimum_filter1d(gain, width), width / RATE)[:, None]


# How long a caption may be, on two lines.
LONGEST = 84


def sentences(text):
    """Where a sentence ends, or a colon promises something."""
    return re.findall(r'\S.*?(?:[.:?](?=\s|$))', text)


def captions(lines):
    """What is said, as WebVTT. Someone reads it who does not hear it, so it stays until the next one."""
    cues = []
    for line in lines.values():
        ends = [index for index, (word, _, _) in enumerate(line['words'], 1) if word[-1] in '.:?']
        for sentence, first, last in zip(sentences(line['text']), [0, *ends[:-1]], ends, strict=True):
            start = line['at'] + line['words'][first][1]
            end = line['at'] + line['words'][last - 1][2]
            parts = [sentence]
            if len(sentence) > LONGEST:
                # At the comma that is closest to the middle.
                commas = [match.end() for match in re.finditer(', ', sentence)]
                comma = min(commas, key=lambda place: abs(place - len(sentence) / 2))
                parts = [sentence[:comma].strip(), sentence[comma:]]
            for part in parts:
                seconds = (end - start) * len(part) / len(sentence)
                cues.append([start, start + seconds, part])
                start += seconds
    for cue, following in zip(cues, [*cues[1:], [float('inf')]]):
        cue[1] = min(cue[1] + 1, following[0])

    def clock(seconds):
        return f'{int(seconds // 60):02}:{seconds % 60:06.3f}'

    return 'WEBVTT\n' + ''.join(
        f'\n{clock(start)} --> {clock(end)}\n{text}\n' for start, end, text in cues
    )


def joined(recording, cut):
    """Leaves out what is between the two times of a cut. They are the beginnings of bars, so that the music goes on."""
    if not cut:
        return recording
    first, second = (int(time * RATE) for time in cut)
    width = int(0.05 * RATE)
    # A little before the bars, because the first note of the new one has to be heard whole.
    first, second = first - width, second - width
    fade = np.sin(np.linspace(0, np.pi / 2, width))[:, None]
    both = recording[first : first + width] * fade[::-1] + recording[second : second + width] * fade
    return np.concatenate([recording[:first], both, recording[second + width :]])


def main():
    name = sys.argv[2] if len(sys.argv) > 2 else ''
    voice_folder = ROOT / 'tool/film/voice' / name
    lines = json.loads((voice_folder / 'voice.json').read_text(encoding='utf-8'))
    film = json.loads((ROOT / 'build/film' / name / 'cues.json').read_text())
    length = int(film['seconds'] * RATE)

    voice = np.zeros((length, 2))
    speaks = np.zeros(length)
    for line in lines.values():
        spoken = even(without_rumble(read(voice_folder / line['file']), 70))
        spoken *= amplitude(VOICE - loudness(spoken))
        start = int(line['at'] * RATE)
        voice[start : start + len(spoken)] += spoken
        speaks[max(0, start - int(0.2 * RATE)) : start + len(spoken)] = 1
    # The music comes up a little before the voice has ended, and goes down before it begins.
    speaks = np.clip(smooth(speaks, 1.1), 0, 1)

    recording = joined(without_rumble(read(sys.argv[1]), 35)[int(MUSIC_START * RATE) :], film.get('cut'))[:length]
    ending = MUSIC_END - (film['cut'][1] - film['cut'][0] if 'cut' in film else 0)
    music = np.zeros((length, 2))
    music[: len(recording)] = recording * amplitude(MUSIC - loudness(recording))
    time = np.arange(length) / RATE
    fade = np.interp(time, [0, 0.3, ending - 2.5, ending], [0, 1, 1, 0]) ** 2
    music *= (amplitude(MUSIC_UNDER_VOICE * speaks) * fade)[:, None]

    sounds = np.zeros((length, 2))
    known = {}
    for cue in film['cues']:
        file = cue['file']
        if file not in known:
            known[file] = read(ROOT / f'assets/sounds/{file}.mp3')
        start = int(cue['time'] * RATE)
        data = known[file][: max(0, length - start)]
        sounds[start : start + len(data)] += data * cue['volume']
    sounds *= amplitude(SOUNDS_UNDER_VOICE * speaks)[:, None]

    mix = voice + music + sounds
    mix = limited(mix * amplitude(FILM - loudness(mix)))
    output = ROOT / 'build/film' / name / 'sound.wav'
    soundfile.write(output, mix, RATE, subtype='PCM_24')
    peak = 20 * np.log10(np.abs(resample_poly(mix, 4, 1, axis=0)).max())
    texts = output.with_name('captions.vtt') if name else ROOT / 'site/film/captions.vtt'
    texts.write_text(captions(lines), encoding='utf-8', newline='\n')
    print(f'{output}: {length / RATE:.1f} s, {loudness(mix):.1f} LUFS, peak {peak:.1f} dB, {len(film["cues"])} sounds')


if __name__ == '__main__':
    main()
