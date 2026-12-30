"""Godot에서 프로젝트를 가져온 뒤 python tools/run_regression.py <Godot 실행 파일>로 실행한다."""
import json
import re
import shutil
import subprocess
import sys
import tempfile
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
REPORT = ROOT / "build" / "regression"
GROUPS = [
    "combat-feedback choice-layout achievements journal",
    "swipe swipe-portrait chapters drag scroll",
    "orbit-contact abilities new-skills evolutions balance enemy-projectile relics status upgrade reroll-banish",
    "scene-load world-expansion progression final-fronts weekly modes sets equipment-run companions gacha",
    "touch mobile-options settings-effects settings-close haptics platform-accessibility play-games background-pause",
    "settings-recovery checkpoint-write checkpoint-resume cloud-seed cloud-restore",
    "late-balance:dunes_10 late-balance:dawn_10 late-balance:genesis_10 patterns:genesis_10",
]


def run_group(group):
    with tempfile.TemporaryDirectory(prefix="DalbearUITest-") as location:
        project = Path(location)
        config = (ROOT / "project.godot").read_text(encoding="utf-8")
        original = 'config/name="DALBEAR: Earth Defense"'
        if config.count(original) != 1 or "use_custom_user_dir=true" in config:
            raise ValueError("테스트용 저장 경로 분리 실패")
        config = config.replace(original, f'config/name="{project.name}"')
        (project / "project.godot").write_text(config, encoding="utf-8")
        for name in ("scripts", "autoload", "scenes", "assets", "addons", ".godot/imported"):
            shutil.copytree(ROOT / name, project / name, copy_function=shutil.copyfile)
        for name in ("icon.png", "icon.png.import", ".godot/uid_cache.bin",
                     ".godot/global_script_class_cache.cfg", "tools/cloud_restore_test.gd",
                     "tools/scene_load_test.gd", "tools/scene_load_test.tscn",
                     "tools/cloud_restore_test.tscn", "tools/settings_recovery_test.gd",
                     "tools/settings_recovery_test.tscn", "tools/orbit_contact_test.gd",
                     "tools/orbit_contact_test.tscn", "tools/combat_feedback_test.gd",
                     "tools/combat_feedback_test.tscn", "tools/choice_layout_test.gd",
                     "tools/choice_layout_test.tscn", "tools/journal_test.gd",
                     "tools/journal_test.tscn", "CREDITS.md", "THIRD_PARTY_NOTICES.md"):
            (project / name).parent.mkdir(exist_ok=True)
            shutil.copyfile(ROOT / name, project / name)

        results = []
        for test in group.split():
            scene = "res://scenes/main.tscn"
            mode, _, stage = test.partition(":")
            args = ["--test-" + mode]
            if stage:
                args.append("--stage=" + stage)
            expected = r"TEST (OK|PASS)\b"
            if test in ("swipe", "swipe-portrait", "chapters"):
                scene = "res://scenes/stage_select.tscn"
                if test == "swipe-portrait":
                    args = ["--test-swipe", "--portrait"]
                    expected = r"SWIPE TEST portrait=true.*\s+SWIPE TEST OK"
            if test in ("drag", "scroll"):
                scene = "res://scenes/equipment.tscn"
            if test == "achievements":
                scene = "res://scenes/achievements.tscn"
                expected = "ACHIEVEMENTS TEST PASS"
            if test in ("combat-feedback", "journal", "choice-layout"):
                scene = "res://tools/" + test.replace("-", "_") + "_test.tscn"
                args = []
                expected = test.replace("-", " ").upper() + " TEST PASS"
            if test == "scene-load":
                scene = "res://tools/scene_load_test.tscn"
                args = []
                expected = "SCENE LOAD TEST PASS"
            if test == "orbit-contact":
                scene = "res://tools/orbit_contact_test.tscn"
                args = []
                expected = "ORBIT CONTACT TEST PASS"
            if test in ("checkpoint-write", "cloud-seed"):
                args = ["--test-checkpoint-write"]
                expected = "CHECKPOINT WRITE OK"
            if test in ("checkpoint-write", "checkpoint-resume"):
                args += ["--boss", "--levelup"]
            if test == "cloud-restore":
                scene = "res://tools/cloud_restore_test.tscn"
                args = []
                expected = "CLOUD RESTORE TEST PASS"
            if test == "settings-recovery":
                scene = "res://tools/settings_recovery_test.tscn"
                args = [project.name]
                expected = "SETTINGS RECOVERY TEST PASS"

            cmd = [sys.argv[1], "--headless", "--path", location, "--fixed-fps", "60",
                   scene, "--", *args]
            log = REPORT / (test.replace(":", "-") + ".log")
            with log.open("wb") as out:
                try:
                    code = subprocess.run(cmd, stdout=out, stderr=subprocess.STDOUT, timeout=90).returncode
                except subprocess.TimeoutExpired:
                    code = -1
            text = log.read_text(encoding="utf-8", errors="replace")
            passed = code == 0 and re.search(expected, text) and not re.search(
                r"ERROR:|TEST FAIL|instances were leaked", text)
            if stage:
                passed = passed and f"stage={stage} " in text
            results.append({"name": test, "status": "passed" if passed else "failed",
                            "file": log.relative_to(ROOT).as_posix()})
        return results


if __name__ == "__main__":
    if len(sys.argv) != 2 or not shutil.which(sys.argv[1]):
        sys.exit("Godot 실행 파일 경로를 지정하세요.")
    REPORT.mkdir(parents=True, exist_ok=True)
    with ThreadPoolExecutor(max_workers=3) as pool:
        results = [row for group in pool.map(run_group, GROUPS) for row in group]
    (REPORT / "results.json").write_text(json.dumps(results, indent=2), encoding="utf-8")
    failures = [r["name"] for r in results if r["status"] == "failed"]
    print(len(results), "검사 중 실패", failures)
    sys.exit(bool(failures))
