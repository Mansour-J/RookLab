"""Makes assets/maia/maia3-5m.bin from the network that the authors of Maia publish.

    curl -LO https://huggingface.co/UofTCSSLab/Maia3-5M/resolve/main/maia3-5m.pt
    python tool/convert_maia.py maia3-5m.pt

The result has the numbers of the layers that RookLab uses, one after the other in the order of LAYERS, in
half precision. That halves the size, and makes no difference to the moves that anybody could notice.
Weights are turned around, so that lib/maia/network.dart can work on whole rows.

Needs nothing but Python. A .pt file is a zip file with a pickle, which could contain any program, so this
only accepts what a list of numbers needs.
"""

import array
import hashlib
import pickle
import struct
import sys
import zipfile
from collections import OrderedDict

SHA256 = "ba14208b2992d85502f5fb501934abf6aaaeb355e9f3fdf90e326911f562524f"

BLOCK = [
    ("self_attn.mha.in_proj_weight", (768, 256)),
    ("self_attn.mha.out_proj.weight", (256, 256)),
    ("self_attn.sm2.weight", (64, 256)),
    ("self_attn.sm2.bias", (64,)),
    ("self_attn.ln1.weight", (64,)),
    ("self_attn.ln1.bias", (64,)),
    ("self_attn.sm3.weight", (512, 64)),
    ("self_attn.sm3.bias", (512,)),
    ("self_attn.ln2.weight", (512,)),
    ("self_attn.ln2.bias", (512,)),
    ("norm1.weight", (256,)),
    ("linear1.weight", (512, 256)),
    ("linear1.bias", (512,)),
    ("linear2.weight", (256, 512)),
    ("linear2.bias", (256,)),
    ("norm2.weight", (256,)),
]
LAYERS = [
    ("elo_embedding_low.weight", (1, 128)),
    ("elo_embedding_high.weight", (1, 128)),
    ("token_projection.weight", (256, 352)),
    ("token_projection.bias", (256,)),
    ("gab_shared_weight", (4096, 64)),
    *((f"transformer.layers.{i}.{name}", shape) for i in range(8) for name, shape in BLOCK),
    ("transformer.norm.weight", (256,)),
    ("transformer.norm.bias", (256,)),
    ("proj_sq_from.weight", (256, 256)),
    ("proj_sq_to.weight", (256, 256)),
    ("promo_bias_proj.weight", (4, 256)),
]


class Tensors(pickle.Unpickler):
    def __init__(self, archive, root):
        super().__init__(archive.open(f"{root}/data.pkl"))
        self.archive, self.root = archive, root

    def find_class(self, module, name):
        if (module, name) == ("collections", "OrderedDict"):
            return OrderedDict
        if (module, name) == ("torch._utils", "_rebuild_tensor_v2"):
            return lambda numbers, offset, size, stride, *_: (numbers, offset, size, stride)
        if (module, name) == ("torch", "FloatStorage"):
            return "float32"
        raise pickle.UnpicklingError(f"{module}.{name} has no place in a list of numbers")

    def persistent_load(self, key):
        _, kind, name, _, _ = key
        assert kind == "float32", kind
        numbers = array.array("f", self.archive.read(f"{self.root}/data/{name}"))
        if sys.byteorder == "big":
            numbers.byteswap()
        return numbers


def main(path):
    with open(path, "rb") as file:
        found = hashlib.sha256(file.read()).hexdigest()
    if found != SHA256:
        sys.exit(f"{path} is another file than expected: {found}")
    with zipfile.ZipFile(path) as archive:
        tensors = Tensors(archive, archive.namelist()[0].split("/")[0]).load()
    tensors = tensors.get("model_state_dict", tensors)
    tensors = {name.replace("smolgen", "gab"): tensor for name, tensor in tensors.items()}

    with open("assets/maia/maia3-5m.bin", "wb") as output:
        for name, shape in LAYERS:
            numbers, offset, size, stride = tensors.pop(name)
            assert tuple(size) == shape, (name, size)
            if len(shape) == 1:
                values = [numbers[offset + i * stride[0]] for i in range(shape[0])]
            else:
                values = [
                    numbers[offset + row * stride[0] + column * stride[1]]
                    for column in range(shape[1])
                    for row in range(shape[0])
                ]
            output.write(struct.pack(f"<{len(values)}e", *values))
    print("Not used:", *tensors)


if __name__ == "__main__":
    main(sys.argv[1])
