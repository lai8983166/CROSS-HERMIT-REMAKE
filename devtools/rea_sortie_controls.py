"""Query the original world tick and player input with the project's pinned REA setup."""
import argparse
import gzip
import hashlib
import json
import os
from pathlib import Path

from tools.rea_native_pilot import evidence
from tools.rea_wait_chain import ENV_ROOT, HiddenMCP, PACKAGE, ROOT, TARGET

IMAGE_SHA = "588b4288e4c737dc489d2b9bc0652cca85e3d668b1784942ef4b4bda916f1005"
# Prior function entry hints from the world, selection and route audits.
ROOTS = """
4539b0 46b470 46ea10 46efa0 46fd70 46f170 46f440 46b760 48d720
48f100 48ce60 48d5d0 48cd90 48dcd0 48dd60 48e2a0 48e5d0 475370
476680 470840 4709d0 43d4e0 43d660 472960 4728e0 46cbd0 46c480
""".split()


def query(directory):
    if hashlib.sha256(TARGET.read_bytes()).hexdigest() != IMAGE_SHA:
        raise ValueError("Unexpected analysis image")
    directory.mkdir(parents=True, exist_ok=False)
    seed = directory / "functions.tsv"
    seed.write_text("".join(f"0x{addr}\tfunction\tsortie_{addr}\n" for addr in ROOTS), encoding="utf8")
    env = {k: v for k, v in os.environ.items() if not k.startswith("REA_GHIDRA_")}
    for key, subdir in (("TEMP", "tmp"), ("TMP", "tmp"), ("USERPROFILE", "home"),
                        ("APPDATA", "config"), ("LOCALAPPDATA", "cache")):
        path = directory / subdir
        path.mkdir(exist_ok=True)
        env[key] = str(path)
    env.update(GHIDRA_INSTALL_DIR="F:/ghidra/ghidra_12.1.3_PUBLIC",
               JAVA_HOME="C:/Program Files/Eclipse Adoptium/jdk-21.0.12.101-hotspot",
               REA_ANALYSIS_PROVIDER="ghidra", REA_GHIDRA_SEED_FILE=str(seed),
               REA_GHIDRA_STARTUP_TIMEOUT_MS="480000")
    if json.loads((PACKAGE / "package.json").read_bytes())["version"] != "6.4.0":
        raise ValueError("Unexpected REA version")
    client = HiddenMCP(PACKAGE / "scripts/rea.mjs", env, directory, "C:/Program Files/nodejs/node.exe")
    with gzip.open(directory / "queries.jsonl.gz", "xt", encoding="utf8") as output:
        def call(name, **args):
            result = client.request("tools/call", {"name": name, "arguments": args}, 570)
            data = evidence(result)
            output.write(json.dumps([name, args, data], ensure_ascii=False) + "\n")
            output.flush()
            print(name, args, flush=True)
            if result.get("isError"):
                raise RuntimeError(f"{name} failed: {str(data)[:500]}")
        opened = False
        try:
            client.request("initialize", {"protocolVersion": "2025-03-26", "capabilities": {},
                           "clientInfo": {"name": "chaomofa-sortie-controls", "version": "1"}}, 30)
            client.notify("notifications/initialized")
            call("open_binary", path=str(TARGET), provider_id="ghidra")
            opened = True
            call("binary_session", expected_package_version="6.4.0")
            call("binary_overview")
            for addr in ROOTS:
                call("procedure_assembly", procedure="0x" + addr)
            for addr in ("46b470", "43d660", "48e5d0"):
                call("xrefs", address="0x" + addr)
                call("procedure_callers", procedure="0x" + addr)
            for addr, length in (("4539fb", 25), ("46b56b", 31), ("48e5fe", 96), ("43d690", 95)):
                call("read_bytes", address="0x" + addr, length=length)
        finally:
            try:
                if opened:
                    call("close_binary")
            finally:
                if client.shutdown():
                    raise RuntimeError("REA did not exit normally")
    if hashlib.sha256(TARGET.read_bytes()).hexdigest() != IMAGE_SHA:
        raise ValueError("Analysis image changed")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("output", type=Path, help="Fresh output directory on F:")
    query(parser.parse_args().output.resolve())
