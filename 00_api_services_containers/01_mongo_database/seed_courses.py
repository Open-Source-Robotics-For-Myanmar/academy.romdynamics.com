"""Seed the MongoDB ``courses`` collection from one-Markdown-file-per-course."""
from __future__ import annotations

import os
import re
from pathlib import Path

import yaml

COURSE_FOLDERS = {
    "01_courses": "course",
    "02_diploma_courses": "diploma",
}
COURSE_ID_RE = re.compile(r"^\d{3}$")
SLUG_RE = re.compile(r"^[a-z0-9][a-z0-9-]{0,119}$")
HEADING_RE = re.compile(r"^(#{3,6})\s+(.+?)\s*$")
VIDEO_RE = re.compile(r"^\s*\d+\.\s+`(.+?)`\s*$")
VIDEO_EXTENSIONS = {
    ".3gp", ".avi", ".flv", ".m2ts", ".m4v", ".mkv", ".mov", ".mp4",
    ".mpeg", ".mpg", ".ogv", ".ts", ".webm", ".wmv",
}


def _lesson_title(filename: str) -> str:
    title = filename.strip()
    suffix = Path(title).suffix.lower()
    return title[:-len(suffix)] if suffix in VIDEO_EXTENSIONS else title


def parse_course_markdown(markdown: str, folder: str, filename: str) -> dict:
    """Parse a single course file into the MongoDB `{slug, data}` shape.

    Files begin with YAML front matter between `---` lines. The remainder is
    the outline: `###`/`####` headings are folders and numbered backtick
    entries are video filenames.
    """
    if folder not in COURSE_FOLDERS:
        raise ValueError(f"Unknown course folder: {folder}")
    parts = markdown.lstrip("\ufeff").splitlines()
    if not parts or parts[0].strip() != "---":
        raise ValueError("Markdown must start with a YAML front matter block.")
    try:
        end = next(index for index in range(1, len(parts)) if parts[index].strip() == "---")
    except StopIteration as exc:
        raise ValueError("YAML front matter must end with a second '---' line.") from exc

    try:
        metadata = yaml.safe_load("\n".join(parts[1:end])) or {}
    except yaml.YAMLError as exc:
        raise ValueError(f"Invalid YAML front matter: {exc}") from exc
    if not isinstance(metadata, dict):
        raise ValueError("YAML front matter must contain key/value fields.")

    course_id = str(metadata.get("course_id", "")).strip()
    if not COURSE_ID_RE.fullmatch(course_id):
        raise ValueError("course_id must be a quoted three-digit ID, e.g. \"028\".")
    slug = str(metadata.get("slug", "")).strip()
    if not SLUG_RE.fullmatch(slug):
        raise ValueError("slug must contain lowercase letters, digits and hyphens.")
    title = str(metadata.get("title", "")).strip()
    if not title:
        raise ValueError("title is required.")

    fees = metadata.get("fees", [])
    if fees is None:
        fees = []
    if not isinstance(fees, list):
        raise ValueError("fees must be a YAML list.")
    for fee in fees:
        if not isinstance(fee, dict) or not {"mode", "amount", "basis"} <= fee.keys():
            raise ValueError("Each fee needs mode, amount, and basis fields.")
        if not isinstance(fee["amount"], (int, float)) or fee["amount"] <= 0:
            raise ValueError("Fee amount must be a positive number.")

    module_sections = COURSE_FOLDERS[folder] == "diploma"
    outline = parse_outline("\n".join(parts[end + 1:]), module_sections=module_sections)
    relative_file = f"{folder}/{filename}"
    data = {
        "slug": slug,
        "course_id": course_id,
        "title": title,
        "source_file": relative_file,
        "course_type": COURSE_FOLDERS[folder],
        "availability": str(metadata.get("availability") or "contact_to_confirm"),
        "fees": fees,
        "outline": outline,
    }
    for key in ("category", "duration", "summary"):
        value = metadata.get(key)
        if value:
            data[key] = str(value).strip()
    return {"slug": slug, "data": data}


def parse_outline(markdown: str, *, module_sections: bool) -> dict:
    sections: list[dict] = []
    stack: list[tuple[int, dict]] = []
    loose: dict | None = None

    for line in markdown.splitlines():
        heading = HEADING_RE.match(line)
        if heading:
            level = len(heading.group(1))
            while stack and stack[-1][0] >= level:
                stack.pop()
            node = {"title": heading.group(2).strip(), "videos": [], "children": []}
            if module_sections and level == 3:
                node["type"] = "module"
            if stack:
                stack[-1][1]["children"].append(node)
            else:
                sections.append(node)
            stack.append((level, node))
            continue

        video = VIDEO_RE.match(line)
        if video:
            if stack:
                stack[-1][1]["videos"].append(_lesson_title(video.group(1)))
            else:
                if loose is None:
                    loose = {"title": "Course videos", "videos": [], "children": []}
                    sections.append(loose)
                loose["videos"].append(_lesson_title(video.group(1)))

    total_videos = _count_videos(sections)
    return {
        "total_videos": total_videos,
        "declared_videos": total_videos,
        "sections": sections,
    }


def _count_videos(nodes: list[dict]) -> int:
    return sum(len(node["videos"]) + _count_videos(node["children"]) for node in nodes)


def build_documents(data_dir: Path) -> list[dict]:
    documents = []
    ids: set[str] = set()
    slugs: set[str] = set()
    for folder in COURSE_FOLDERS:
        course_dir = data_dir / folder
        if not course_dir.is_dir():
            raise FileNotFoundError(f"Course folder does not exist: {course_dir}")
        for path in sorted(course_dir.glob("*.md")):
            doc = parse_course_markdown(
                path.read_text(encoding="utf-8"), folder, path.name
            )
            course_id = doc["data"]["course_id"]
            if course_id in ids:
                raise ValueError(f"Duplicate course_id in course Markdown files: {course_id}")
            if doc["slug"] in slugs:
                raise ValueError(f"Duplicate course slug in Markdown files: {doc['slug']}")
            ids.add(course_id)
            slugs.add(doc["slug"])
            documents.append(doc)
    return sorted(documents, key=lambda doc: doc["data"]["course_id"])


def seed_courses(db) -> int:
    """Sync every Markdown course into MongoDB; Markdown is the source of truth."""
    data_dir = Path(os.getenv("COURSE_DATA_DIR", "/app/course_data"))
    documents = build_documents(data_dir)
    courses = db["courses"]
    for document in documents:
        courses.replace_one({"slug": document["slug"]}, document, upsert=True)
    courses.create_index("slug", unique=True)
    return len(documents)


if __name__ == "__main__":
    import sys

    sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "shared"))
    from db import get_db

    print(f"Seeded {seed_courses(get_db(os.environ['MONGODB_URI']))} courses.")
