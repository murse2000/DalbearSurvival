"""단일 앱 실행의 logcat 파일별로 Godot 렌더러와 셰이더 오류 위치를 요약한다."""
import argparse
import json
import re
from pathlib import Path


def inspect_log(path):
    raw = path.read_bytes()
    encoding = "utf-16" if raw.startswith((b"\xff\xfe", b"\xfe\xff")) else "utf-8-sig"
    devices = set()
    errors = {}
    for number, line in enumerate(raw.decode(encoding, errors="replace").splitlines(), 1):
        device = re.search(r"Using Device(?: #\d+)?:\s*(.+)", line)
        if device:
            devices.add(device[1].strip())
        if "CanvasShaderGLES3: Program linking failed" in line:
            errors.setdefault("캔버스 셰이더 링크 실패", number)
        exceeded = re.search(r"exceed\w*\s+GL_MAX_FRAGMENT_UNIFORM_VECTORS\s*\((\d+)\)", line, re.I)
        if exceeded:
            errors.setdefault(f"프래그먼트 유니폼 한도 초과 ({exceeded[1]})", number)

    # 오류가 없어도 로그만으로 로비나 전투가 그려졌다고 판단할 수 없다.
    if len(devices) != 1:
        note = "GPU 정보가 없거나 여러 장치가 섞여 있습니다. 앱 한 번의 실행 로그가 필요합니다."
    elif errors and "swiftshader" in next(iter(devices)).lower():
        note = "SwiftShader 오류입니다. 동일 APK의 호스트 GPU 및 ARM64 실기기 결과와 비교하세요."
    elif errors:
        note = "해당 GPU의 셰이더 오류를 확인하세요."
    else:
        note = "지정한 오류가 발견되지 않았습니다. 로비와 전투 화면은 별도 확인이 필요합니다."
    return {"file": path.name, "devices": sorted(devices), "first_error_lines": errors,
            "screen_verified": False, "note": note}


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("logs", nargs="+", type=Path)
    args = parser.parse_args()
    try:
        reports = [inspect_log(path) for path in args.logs]
    except OSError as error:
        parser.error(str(error))
    output = Path(__file__).resolve().parents[1] / "build" / "regression" / "android-render.json"
    output.parent.mkdir(parents=True, exist_ok=True)
    output.write_text(json.dumps(reports, indent=2, ensure_ascii=False), encoding="utf-8")
    for report in reports:
        print(report["file"], report["devices"], report["first_error_lines"], report["note"])
    if any(report["first_error_lines"] for report in reports):
        raise SystemExit(1)
    if any(len(report["devices"]) != 1 for report in reports):
        raise SystemExit(2)
