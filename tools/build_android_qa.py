"""Play 설치본과 함께 사용할 오프라인 QA APK를 별도 프로젝트에서 만든다."""
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
OUTPUT = ROOT / "build" / "android-qa" / "Dalbear-QA.apk"


def build(engine):
    with tempfile.TemporaryDirectory(prefix="DalbearAndroidQA-") as folder:
        project = Path(folder)
        config = (ROOT / "project.godot").read_text(encoding="utf-8")
        presets = (ROOT / "export_presets.cfg").read_text(encoding="utf-8")
        package = 'package/unique_name="com.dalbear.earthdefense"'
        plugin = ', "res://addons/GodotPlayGameServices/plugin.cfg"'
        if package not in presets or plugin not in config:
            raise ValueError("앱 ID와 Play 플러그인 설정을 확인하세요.")
        # 기본 Android 템플릿으로 내보내 네이티브 로그인과 클라우드 요청을 차단한다.
        config = config.replace(plugin, "").replace("DALBEAR: Earth Defense", "DALBEAR QA")
        presets = presets.replace(package, 'package/unique_name="com.dalbear.earthdefense.qa"')
        presets = presets.replace('package/name="DALBEAR"', 'package/name="DALBEAR QA"')
        presets = presets.replace("gradle_build/use_gradle_build=true", "gradle_build/use_gradle_build=false")
        (project / "project.godot").write_text(config, encoding="utf-8")
        (project / "export_presets.cfg").write_text(presets, encoding="utf-8")
        for name in ("assets", "scripts", "scenes", "autoload", "addons", ".godot/imported"):
            shutil.copytree(ROOT / name, project / name, copy_function=shutil.copyfile)
        for name in ("CREDITS.md", "THIRD_PARTY_NOTICES.md", "icon.png", "icon.png.import",
                     ".godot/uid_cache.bin", ".godot/global_script_class_cache.cfg"):
            shutil.copyfile(ROOT / name, project / name)
        apk = project / "Dalbear-QA.apk"
        subprocess.run([engine, "--headless", "--path", folder, "--export-debug", "Android", str(apk)],
                       check=True)
        OUTPUT.parent.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(apk, OUTPUT)
        print(OUTPUT)


if __name__ == "__main__":
    build(sys.argv[1])
