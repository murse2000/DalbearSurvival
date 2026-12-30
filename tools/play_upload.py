#!/usr/bin/env python3
"""Upload an Android App Bundle to Google Play via the Play Developer API.

One-time setup
--------------
1. Create a Google Cloud project and enable "Google Play Android Developer API".
2. Create a service account and download its JSON key.
3. In Play Console -> Users and permissions -> API access, link the project and
   give the service account "Release to testing tracks" (or Admin) for the app.
4. Save the JSON key to secrets/play-service-account.json

Usage
-----
    python tools/play_upload.py --check
    python tools/play_upload.py --aab build/DALBEAR.aab --track internal \
        --notes "전투 연출과 이어하기 개선"

--check는 접근 가능한 트랙과 버전만 조회한다. --aab를 지정하면 번들을
업로드하고 지정한 트랙에 반영한다. 기본 상태는 completed이다.
단계적 배포는 --status inProgress --user-fraction 0.1처럼 비율을 지정한다.
"""

from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path

from google.oauth2 import service_account
from googleapiclient.discovery import build
from googleapiclient.errors import HttpError
from googleapiclient.http import MediaFileUpload

SCOPES = ["https://www.googleapis.com/auth/androidpublisher"]
DEFAULT_PACKAGE = "com.dalbear.earthdefense"
DEFAULT_CREDENTIALS = Path("secrets/play-service-account.json")


def fail(message: str, code: int = 1) -> "NoReturn":
    print(f"ERROR: {message}", file=sys.stderr)
    raise SystemExit(code)


def load_service(credentials_path: Path, package: str):
    if not credentials_path.is_file():
        fail(
            f"credentials not found: {credentials_path}\n"
            "Create a service account key and save it there (see the docstring)."
        )
    try:
        creds = service_account.Credentials.from_service_account_file(
            str(credentials_path), scopes=SCOPES
        )
        return build("androidpublisher", "v3", credentials=creds, cache_discovery=False)
    except Exception as exc:  # noqa: BLE001 - surface a readable setup error
        fail(f"could not authenticate with {credentials_path}: {exc}")


def explain_http_error(exc: HttpError, package: str) -> str:
    status = getattr(exc.resp, "status", "?")
    detail = exc.content.decode("utf-8", "replace") if exc.content else ""
    hints = {
        401: "The service account key is invalid or the API is not enabled.",
        403: (
            "The service account has no access to this app. In Play Console -> "
            "Users and permissions -> Invite new users, invite the service account "
            "email and grant 'Release to testing tracks' for this app."
        ),
        404: f"App '{package}' was not found or is not accessible to this account.",
    }
    hint = hints.get(status, "")
    return f"HTTP {status}: {hint}\n{detail}".strip()


def new_edit(service, package: str) -> str:
    return service.edits().insert(packageName=package, body={}).execute()["id"]


def cmd_check(service, package: str) -> None:
    edit_id = new_edit(service, package)
    try:
        tracks = service.edits().tracks().list(
            packageName=package, editId=edit_id
        ).execute().get("tracks", [])
        bundles = service.edits().bundles().list(
            packageName=package, editId=edit_id
        ).execute().get("bundles", [])
        print(f"OK  package={package}")
        print(f"    accessible tracks: {', '.join(t['track'] for t in tracks) or '(none)'}")
        versions = sorted({b["versionCode"] for b in bundles})
        print(f"    bundles in library: {versions or '(none)'}")
    finally:
        service.edits().delete(packageName=package, editId=edit_id).execute()


def cmd_upload(
    service,
    package: str,
    aab: Path,
    track: str,
    status: str,
    notes: dict[str, str] | None,
    release_name: str | None,
    user_fraction: float | None = None,
) -> None:
    if not aab.is_file():
        fail(f"AAB not found: {aab}")

    print(f"-> creating edit for {package}")
    edit_id = new_edit(service, package)
    committed = False
    try:
        print(f"-> uploading {aab.name} ({aab.stat().st_size / 1024 / 1024:.1f} MiB)")
        media = MediaFileUpload(
            str(aab), mimetype="application/octet-stream", resumable=True
        )
        bundle = service.edits().bundles().upload(
            packageName=package, editId=edit_id, media_body=media
        ).execute()
        version_code = str(bundle["versionCode"])
        print(f"   uploaded versionCode={version_code}")

        release = {
            "versionCodes": [version_code],
            "status": status,
        }
        if user_fraction is not None:
            release["userFraction"] = user_fraction
        if release_name:
            release["name"] = release_name
        if notes:
            release["releaseNotes"] = [
                {"language": lang, "text": text} for lang, text in notes.items()
            ]

        print(f"-> assigning versionCode {version_code} to track '{track}' ({status})")
        service.edits().tracks().update(
            packageName=package,
            editId=edit_id,
            track=track,
            body={"releases": [release]},
        ).execute()

        print("-> committing edit")
        service.edits().commit(packageName=package, editId=edit_id).execute()
        committed = True
        print(f"DONE  {package} versionCode {version_code} -> {track} ({status})")
    finally:
        if not committed:
            try:
                service.edits().delete(packageName=package, editId=edit_id).execute()
                print("   rolled back uncommitted edit")
            except Exception:  # noqa: BLE001 - best effort cleanup
                pass


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--package", default=DEFAULT_PACKAGE)
    parser.add_argument("--credentials", type=Path, default=DEFAULT_CREDENTIALS)
    action = parser.add_mutually_exclusive_group(required=True)
    action.add_argument("--check", action="store_true", help="접근 권한과 트랙만 조회")
    action.add_argument("--aab", type=Path, help="업로드할 Android App Bundle 경로")
    parser.add_argument("--track", default="internal", help="track id (default: internal)")
    parser.add_argument(
        "--status",
        default="completed",
        choices=["draft", "inProgress", "halted", "completed"],
        help="release status (default: completed)",
    )
    parser.add_argument("--user-fraction", type=float, help="단계적 배포 대상 비율 (예: 0.1)")
    parser.add_argument("--name", default=None, help="optional release name")
    note_source = parser.add_mutually_exclusive_group()
    note_source.add_argument("--notes", help="single release note (ko-KR)")
    note_source.add_argument("--notes-file", type=Path, help="JSON file of {lang: text}")
    args = parser.parse_args()

    if args.user_fraction is not None:
        if args.check or args.status not in ("inProgress", "halted"):
            parser.error("--user-fraction은 inProgress 또는 halted 상태의 업로드에만 사용할 수 있습니다.")
        if not 0 < args.user_fraction < 1:
            parser.error("단계적 배포 비율은 0보다 크고 1보다 작아야 합니다.")
    elif not args.check and args.status == "inProgress":
        parser.error("단계적 배포에는 --user-fraction이 필요합니다.")

    try:
        if args.check:
            cmd_check(load_service(args.credentials, args.package), args.package)
            return

        if args.aab.suffix.lower() != ".aab" or not args.aab.is_file():
            parser.error("업로드할 .aab 파일 경로를 확인하세요.")
        if args.notes_file:
            try:
                notes = json.loads(args.notes_file.read_text(encoding="utf-8-sig"))
            except (OSError, ValueError) as exc:
                parser.error(f"출시 노트 파일을 읽을 수 없습니다. {exc}")
            if not isinstance(notes, dict) or not notes or any(
                not lang.strip() or not isinstance(note, str) or not note.strip()
                for lang, note in notes.items()
            ):
                parser.error("출시 노트는 언어 코드별로 내용이 있는 JSON 객체여야 합니다.")
        elif args.notes is not None:
            if not args.notes.strip():
                parser.error("출시 노트 내용이 비어 있습니다.")
            notes = {"ko-KR": args.notes}
        else:
            # 이전 버전의 문구가 새 배포에 자동으로 붙지 않도록 한다.
            notes = None

        cmd_upload(
            load_service(args.credentials, args.package),
            args.package,
            args.aab,
            args.track,
            args.status,
            notes,
            args.name,
            args.user_fraction,
        )
    except HttpError as exc:
        fail(explain_http_error(exc, args.package))


if __name__ == "__main__":
    main()
