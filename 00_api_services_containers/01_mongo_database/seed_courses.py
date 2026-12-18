"""Seed the MongoDB ``courses`` collection from the two Markdown catalogues.

Mounted read-only into ``02_courses`` as ``/app/seed_courses.py`` and called
from its lifespan on every start. Seeding is idempotent: courses are inserted
when missing, while outlines already edited in the admin console are kept.

The Markdown files are the primary source. ``legacy_courses.json`` only
supplies commercial fields (fees, category, duration, summary, availability)
that the Markdown files do not contain, so checkout keeps working.
"""
from __future__ import annotations

import json
import os
import re
from pathlib import Path

COURSE_SLUGS = {
    # 02_diploma_courses.md
    "001": "robotics-engineering",
    "002": "ai-engineering",
    "003": "robotics-engineering-second-year",
    "004": "embedded-engineering",
    # 01_Courses_video_list.md
    "007": "robotics-developer",
    "008": "robot-arm-kinematics-and-perception",
    "009": "mobile-robot-design",
    "010": "robot-arm-design",
    "011": "ros2-robotics-programming",
    "012": "embedded-linux",
    "013": "embedded-controller-stm32",
    "014": "cpp-for-ai-and-robotics",
    "015": "linux-system-administration",
    "016": "linux-for-ai-and-robotics",
    "017": "real-time-operating-systems",
    "018": "open-source-developer",
    "019": "basic-electronics-and-circuit-design",
    "020": "px4-drone",
    "021": "digital-signal-processing",
    "022": "ai-crash-course",
    "023": "reinforcement-learning-ai-agent-builder",
    "024": "nlp-transformer-architectures",
    "025": "ros2-moveit2-robot-arm-programming",
    "026": "full-stack-system-architect",
    "027": "mathematics-for-robotics-and-ai",
}

STUDENT_LIST = "01_Courses_video_list.md"
DIPLOMA_LIST = "02_diploma_courses.md"

COURSE_RE = re.compile(r"^## (\d{3})\s+(.+)$")
GLANCE_RE = re.compile(r"^\|\s*(\d{3})\s+(.+?)\s*\|\s*([\d,]+)\s*\|$")
DECLARED_RE = re.compile(r"^\*\*([\d,]+) videos\*\*$")
HEADING_RE = re.compile(r"^(#{3,6})\s+(.+?)\s*$")
VIDEO_RE = re.compile(r"^\s*\d+\.\s+`(.+?)`\s*$")


def _node(title: str, level: int, module: bool) -> dict:
    node = {"title": title, "videos": [], "children": []}
    if module and level == 3:
        node["type"] = "module"
    return node


def _count_videos(nodes: list[dict]) -> int:
    return sum(len(n["videos"]) + _count_videos(n["children"]) for n in nodes)


def parse_outlines(path: Path, *, module_sections: bool) -> dict[str, dict]:
    """Parse ``###``/``####`` folders and numbered videos into nested sections."""
    outlines: dict[str, dict] = {}
    course_id: str | None = None
    declared = 0
    sections: list[dict] = []
    stack: list[tuple[int, dict]] = []
    loose: dict | None = None

    def finish() -> None:
        if course_id is not None:
            outlines[course_id] = {
                "total_videos": _count_videos(sections),
                "declared_videos": declared,
                "sections": sections,
            }

    for line in path.read_text(encoding="utf-8").splitlines():
        course = COURSE_RE.match(line)
        if course:
            finish()
            course_id, declared, sections, stack, loose = (
                course.group(1), 0, [], [], None
            )
            continue
        if course_id is None:
            continue
        declared_match = DECLARED_RE.match(line.strip())
        if declared_match:
            declared = int(declared_match.group(1).replace(",", ""))
            continue
        heading = HEADING_RE.match(line)
        if heading:
            level = len(heading.group(1))
            while stack and stack[-1][0] >= level:
                stack.pop()
            node = _node(heading.group(2).strip(), level, module_sections)
            if stack:
                stack[-1][1]["children"].append(node)
            else:
                sections.append(node)
            stack.append((level, node))
            continue
        video = VIDEO_RE.match(line)
        if video:
            if stack:
                stack[-1][1]["videos"].append(video.group(1))
            else:
                if loose is None:
                    loose = _node("Course videos", 3, module_sections)
                    sections.append(loose)
                loose["videos"].append(video.group(1))
    finish()
    return outlines


def parse_glance(path: Path) -> dict[str, dict]:
    """Every course listed in the file, including the 0-video ones."""
    courses: dict[str, dict] = {}
    for line in path.read_text(encoding="utf-8").splitlines():
        match = GLANCE_RE.match(line.strip())
        if match:
            cid, title, videos = match.groups()
            courses[cid] = {
                "title": title.strip(),
                "declared_videos": int(videos.replace(",", "")),
            }
    return courses


def build_documents(data_dir: Path) -> list[dict]:
    student = data_dir / STUDENT_LIST
    diploma = data_dir / DIPLOMA_LIST
    glance = parse_glance(student)
    glance.update(parse_glance(diploma))
    outlines = parse_outlines(student, module_sections=False)
    outlines.update(parse_outlines(diploma, module_sections=True))

    legacy_file = data_dir / "legacy_courses.json"
    legacy = json.loads(legacy_file.read_text(encoding="utf-8")) if legacy_file.exists() else {}

    documents = []
    for cid, entry in sorted(glance.items()):
        slug = COURSE_SLUGS.get(cid, f"course-{cid}")
        outline = outlines.get(cid) or {
            "total_videos": 0,
            "declared_videos": entry["declared_videos"],
            "sections": [],
        }
        source_file = DIPLOMA_LIST if cid in ("001", "002", "003", "004", "005", "006") else STUDENT_LIST
        old = legacy.get(cid, {})
        data = {
            "slug": slug,
            "course_id": cid,
            "title": entry["title"],
            "source_file": source_file,
            "course_type": "diploma" if source_file == DIPLOMA_LIST else "course",
            "availability": old.get("availability", "contact_to_confirm"),
            "fees": old.get("fees", []),
            "outline": outline,
        }
        for field in ("category", "duration", "summary"):
            if old.get(field):
                data[field] = old[field]
        documents.append({"slug": slug, "data": data})
    return documents


def seed_courses(db) -> int:
    """Insert missing courses and fill missing outlines; return the doc count."""
    data_dir = Path(os.getenv("COURSE_DATA_DIR", "/app/course_data"))
    documents = build_documents(data_dir)
    courses = db["courses"]
    for document in documents:
        existing = courses.find_one({"slug": document["slug"]})
        if existing is None:
            courses.insert_one(document)
            continue
        data = existing.get("data") or {}
        updates = {}
        if not data.get("outline"):
            updates["data.outline"] = document["data"]["outline"]
        if "source_file" not in data:
            updates["data.source_file"] = document["data"]["source_file"]
        if updates:
            courses.update_one({"_id": existing["_id"]}, {"$set": updates})
    courses.create_index("slug", unique=True)
    return len(documents)


if __name__ == "__main__":
    # Standalone use: MONGODB_URI=mongodb://… python seed_courses.py
    import sys

    sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "shared"))
    from db import get_db

    print(f"Seeded {seed_courses(get_db(os.environ['MONGODB_URI']))} courses.")
