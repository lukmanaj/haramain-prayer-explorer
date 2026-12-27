"""Build the browser-based Shiny app from the pinned Posit release."""
import argparse
import hashlib
import json
from pathlib import Path, PurePosixPath
import shutil
import tarfile

ROOT = Path(__file__).resolve().parent
RELEASE = "shinylive-0.11.2"
RELEASE_SHA256 = "6b8345e6aa2699779364f2079a6eb8835bc399a57e84f3929a66d0b0fd3ed4c5"


def build(archive, destination):
    with archive.open("rb") as file:
        if hashlib.file_digest(file, "sha256").hexdigest() != RELEASE_SHA256:
            raise SystemExit("The Shinylive archive checksum does not match the pinned release.")

    destination.mkdir(parents=True)
    template = None
    with tarfile.open(archive, "r|gz") as bundle:
        for member in bundle:
            path = PurePosixPath(member.name)
            if (
                not member.isfile() or path.is_absolute() or ".." in path.parts
                or not path.parts or path.parts[0] != RELEASE
            ):
                continue

            relative = path.parts[1:]
            if relative == ("export_template", "index.html"):
                template = bundle.extractfile(member).read().decode("utf-8")
                continue
            runtime_asset = (
                len(relative) == 1
                or (relative[0] == "shinylive" and relative[1] == "webr")
                or (relative[0] == "shinylive" and len(relative) == 2
                    and relative[1] != "examples.json")
            )
            if runtime_asset:
                target = destination.joinpath(*relative)
                target.parent.mkdir(parents=True, exist_ok=True)
                with target.open("wb") as output:
                    shutil.copyfileobj(bundle.extractfile(member), output)

    if not template:
        raise SystemExit("The Shinylive export template is missing.")

    # Relative runtime URLs keep the service worker within the project URL.
    replacements = {
        "{{#title}}": "", "{{/title}}": "", "{{.}}": "Haramain Prayer Explorer",
        "{{REL_PATH}}": "", "{{APP_ENGINE}}": "r", "{{{ include_in_head }}}": "",
        "{{{ include_before_body }}}": "", "{{{ include_after_body }}}": "",
    }
    for marker, value in replacements.items():
        template = template.replace(marker, value)
    if "{{" in template:
        raise SystemExit("Unexpected placeholder in the Shinylive template.")
    (destination / "index.html").write_text(template, encoding="utf-8")
    (destination / ".nojekyll").touch()

    app = ROOT / "app"
    files = [path for path in app.rglob("*") if path.is_file() and not any(
        part.startswith(".") for part in path.relative_to(app).parts
    )]
    files.sort(key=lambda path: (path != app / "app.R", path.relative_to(app).as_posix()))
    if not files or files[0] != app / "app.R":
        raise SystemExit("app/app.R is missing.")
    payload = [
        {"name": path.relative_to(app).as_posix(), "type": "text",
         "content": path.read_text(encoding="utf-8")}
        for path in files
    ]
    (destination / "app.json").write_text(
        json.dumps(payload, ensure_ascii=False, separators=(",", ":")), encoding="utf-8"
    )

    shutil.copytree(ROOT / "wasm-packages", destination / "shinylive" / "webr" / "packages")
    print(f"Built Haramain Prayer Explorer in {destination}")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("archive", type=Path, help="Official Shinylive release tarball")
    parser.add_argument("destination", type=Path, help="New output directory")
    args = parser.parse_args()
    build(args.archive, args.destination)
