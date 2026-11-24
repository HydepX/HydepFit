"""Prepare full-frame exercise media at 1080 px or taller without retiming its GIF frames."""

import json
import subprocess
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
from tempfile import TemporaryDirectory

SCALE = "scale=-1:'max(1080,ih)':flags=lanczos+accurate_rnd,unsharp=5:5:0.28"


def probe(path: Path) -> dict:
    output = subprocess.check_output([
        "ffprobe", "-v", "error", "-select_streams", "v:0", "-show_entries",
        "stream=width,height:packet=duration", "-of", "json", str(path)
    ])
    result = json.loads(output)
    return {
        "width": result["streams"][0]["width"],
        "height": result["streams"][0]["height"],
        "durations": [int(packet["duration"]) for packet in result.get("packets", []) if "duration" in packet],
    }


def prepare(source: Path, output: Path) -> None:
    original = probe(source)
    command = ["ffmpeg", "-nostdin", "-v", "error", "-y", "-threads", "2", "-i", str(source)]
    if source.suffix == ".gif":
        # A palette fitted to the enlarged frames preserves both grayscale and muscle highlights.
        filters = (
            f"[0:v]{SCALE},split[clean][pixels];"
            "[clean]palettegen=reserve_transparent=1:stats_mode=full[palette];"
            "[pixels][palette]paletteuse=dither=sierra2_4a:diff_mode=rectangle"
        )
        command += [
            "-filter_complex_threads", "1", "-filter_complex", filters, "-fps_mode", "passthrough",
            "-loop", "0", "-final_delay", str(original["durations"][-1])
        ]
    elif source.suffix == ".webp":
        command += ["-filter_threads", "1", "-vf", SCALE, "-c:v", "libwebp", "-lossless", "1"]
    else:
        raise ValueError(f"Unsupported exercise media: {source.name}")
    subprocess.run(command + [str(output)], check=True)
    prepared = probe(output)
    if prepared["height"] < 1080 or abs(prepared["width"] - original["width"] * prepared["height"] / original["height"]) > 1:
        raise ValueError(f"Aspect ratio or height changed unexpectedly: {output.name}")
    if source.suffix == ".gif" and prepared["durations"] != original["durations"]:
        raise ValueError(f"GIF timing changed: {output.name}")


def prepare_library(media: Path, files: dict[str, bytes]) -> None:
    with TemporaryDirectory(prefix=".exercise-media-", dir=media.parent) as staging:
        source_dir = Path(staging) / "originals"
        converted_dir = Path(staging) / "prepared"
        source_dir.mkdir()
        converted_dir.mkdir()
        for name, content in files.items():
            (source_dir / name).write_bytes(content)
        with ThreadPoolExecutor(max_workers=4) as pool:
            list(pool.map(lambda name: prepare(source_dir / name, converted_dir / name), files))
        for name in files:
            (converted_dir / name).replace(media / name)
    print(f"Prepared {len(files)} full-frame assets, GIF timings verified")
