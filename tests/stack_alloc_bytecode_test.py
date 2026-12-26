"""Exercise the OStackAlloc bytecode ABI without requiring a future Haxe compiler."""
import os
import pathlib
import struct
import subprocess
import sys
import tempfile

OPS = {
    "int": 1, "null": 6, "call0": 24, "callclosure": 32, "field": 38,
    "setfield": 39, "jeq": 56, "safecast": 63, "ret": 67, "new": 82,
    "enumfield": 93, "assert": 95, "stackalloc": 102,
}


def index(value):
    if value < 0:
        return bytes([0xA0 | ((-value) >> 8), (-value) & 255])
    if value < 128:
        return bytes([value])
    return bytes([0x80 | (value >> 8), value & 255])


def seq(values):
    return b"".join(map(index, values))


def op(name, *args):
    return bytes([OPS[name]]) + seq(args)


def stack(dst, p2, *regs):
    return op("stackalloc", dst, p2, len(regs), *regs)


def typ(kind, *args):
    return bytes([kind]) + seq(args)


def func(t, findex, regs, body):
    return seq([t, findex, len(regs), len(body), *regs]) + b"".join(body)


def check():
    return [op("jeq", 3, 1, 1), op("assert")]


def bytecode():
    strings = [b"Scalar", b"value", b"Enum", b"One", b"Struct",
               b"std", b"gc_major", b"RefHolder", b"child"]
    strings_data = b"".join(x + b"\0" for x in strings)
    # void, int, dyn, object, virtual, enum, unbound function, bound closure,
    # entrypoint, struct, object holding a GC pointer.
    types = [
        typ(0), typ(3), typ(9),
        typ(11, 0, -1, 0, 1, 0, 0, 1, 1),
        typ(15, 1, 1, 1),
        typ(18, 2, 0, 1, 3, 1, 1),
        typ(10, 1, 3, 1), typ(10, 0, 1), typ(10, 0, 0),
        typ(21, 4, -1, 0, 1, 0, 0, 1, 1),
        typ(11, 7, -1, 0, 1, 0, 0, 8, 3),
    ]
    body = [op("int", 1, 0)]
    body += [stack(2, 0), op("setfield", 2, 0, 1), op("field", 3, 2, 0)] + check()
    body += [stack(4, 0, 1), op("safecast", 3, 4)] + check()
    body += [stack(5, 0), op("setfield", 5, 0, 1), op("field", 3, 5, 0)] + check()
    body += [stack(6, 0, 1), op("enumfield", 3, 6, 0, 0)] + check()
    body += [stack(7, 1, 2), op("callclosure", 3, 7, 0)] + check()
    body += [stack(8, 0), op("setfield", 8, 0, 1), op("field", 3, 8, 0)] + check()
    # Only the stack holder keeps the heap object alive across a major GC.
    body += [stack(9, 0), op("new", 10), op("setfield", 10, 0, 1),
             op("setfield", 9, 0, 10), op("null", 10), op("call0", 0, 2),
             op("field", 10, 9, 0), op("field", 3, 10, 0)] + check()
    body += [op("ret", 0)]
    funcs = [
        func(8, 0, [0, 1, 3, 1, 2, 4, 5, 7, 9, 10, 3], body),
        func(6, 1, [3, 1], [op("field", 1, 0, 0), op("ret", 1)]),
    ]
    return (
        b"HLB\x06" + seq([0, 1, 0, len(strings), 0, len(types), 0, 1, len(funcs), 0, 0])
        + struct.pack("<i", 42) + struct.pack("<i", len(strings_data))
        + strings_data + seq(map(len, strings)) + struct.pack("<i", 0)
        + b"".join(types) + seq([5, 6, 8, 2]) + b"".join(funcs)
    )


if __name__ == "__main__":
    runtime = str(pathlib.Path(sys.argv[1]).resolve())
    with tempfile.TemporaryDirectory() as work:
        path = pathlib.Path(work) / "stack_alloc.hl"
        path.write_bytes(bytecode())
        modes = ["--eager-jit"]
        if os.name == "nt":
            modes.append("--lazy-jit")
        for mode in modes:
            subprocess.run([runtime, mode, str(path)], cwd=work, check=True, timeout=30)
    print("OStackAlloc bytecode passed")
