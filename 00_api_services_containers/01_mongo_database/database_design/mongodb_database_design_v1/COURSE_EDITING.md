# Course Markdown files

Each course is one `.md` file. Course files are separated by type:

- `01_courses/` — regular courses
- `02_diploma_courses/` — diploma courses

The admin panel's **Courses** page creates and edits these files directly on
the server. Saving a file immediately synchronizes its metadata and outline to
MongoDB's `courses` collection.

## File format

Every file starts with YAML front matter between `---` lines. The rest of the
file is the course outline. Use `###` headings for top-level sections, deeper
headings for nested folders, and numbered backtick entries for video names.

```markdown
---
course_id: "028"
slug: mobile-robot-navigation
title: Mobile Robot Navigation
category: Robotics
duration: 4 months
summary: Learn mapping, localization and navigation for mobile robots.
availability: contact_to_confirm
fees:
  - mode: Online Live Class
    amount: 500000
    basis: month
---

### Module 1 — Navigation

#### Localization

1. `01 Introduction.mp4`
2. `02 Localization.mp4`
```

Required fields are `course_id`, `slug`, and `title`. `course_id` must be a
unique three-digit string; `slug` must be unique, lowercase, and use hyphens.
`fees` may be an empty list. Each fee needs `mode`, `amount`, and `basis`.

The admin panel suggests the next available ID and filename. Do not reuse an
existing ID or slug. To retire a course, set its `availability` to
`temporarily_closed` rather than deleting its file, so existing payments keep
their course reference.
