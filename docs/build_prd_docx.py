"""Build a styled DOCX version of the PureMail PRD from docs/PRD.md."""

from __future__ import annotations

import re
from pathlib import Path

from docx import Document
from docx.enum.section import WD_SECTION
from docx.enum.table import WD_ALIGN_VERTICAL, WD_TABLE_ALIGNMENT
from docx.enum.text import WD_ALIGN_PARAGRAPH, WD_BREAK, WD_LINE_SPACING, WD_TAB_ALIGNMENT
from docx.oxml import OxmlElement
from docx.oxml.ns import qn
from docx.shared import Cm, Pt, RGBColor

ROOT = Path(__file__).resolve().parent.parent
SOURCE = ROOT / "docs" / "PRD.md"
OUTPUT = ROOT / "docs" / "PureMail-产品需求文档-v1.1.docx"

BODY_FONT = "微软雅黑"
CODE_FONT = "Consolas"
INK = RGBColor(0x1F, 0x29, 0x37)
MUTED = RGBColor(0x6B, 0x72, 0x80)
PRIMARY = RGBColor(0x2B, 0x5C, 0xE6)
DANGER = RGBColor(0xB9, 0x1C, 0x1C)
CONTENT_WIDTH_CM = 16.6


def set_east_asia(run, font: str = BODY_FONT) -> None:
    run.font.name = font
    rpr = run._element.get_or_add_rPr()
    rfonts = rpr.find(qn("w:rFonts"))
    if rfonts is None:
        rfonts = OxmlElement("w:rFonts")
        rpr.append(rfonts)
    rfonts.set(qn("w:eastAsia"), font)
    rfonts.set(qn("w:ascii"), font)
    rfonts.set(qn("w:hAnsi"), font)


def shade(cell_or_paragraph, fill: str) -> None:
    element = cell_or_paragraph._element
    pr = element.get_or_add_tcPr() if element.tag.endswith("tc") else element.get_or_add_pPr()
    shd = OxmlElement("w:shd")
    shd.set(qn("w:val"), "clear")
    shd.set(qn("w:color"), "auto")
    shd.set(qn("w:fill"), fill)
    pr.append(shd)


def set_table_borders(table, color: str = "DCE2EC", size: int = 4) -> None:
    tbl_pr = table._tbl.tblPr
    existing = tbl_pr.find(qn("w:tblBorders"))
    if existing is not None:
        tbl_pr.remove(existing)
    borders = OxmlElement("w:tblBorders")
    for edge in ("top", "left", "bottom", "right", "insideH", "insideV"):
        element = OxmlElement(f"w:{edge}")
        element.set(qn("w:val"), "single")
        element.set(qn("w:sz"), str(size))
        element.set(qn("w:space"), "0")
        element.set(qn("w:color"), color)
        borders.append(element)
    tbl_pr.insert_element_before(
        borders, "w:shd", "w:tblLayout", "w:tblCellMar", "w:tblLook",
        "w:tblCaption", "w:tblDescription")


def remove_table_borders(table) -> None:
    tbl_pr = table._tbl.tblPr
    existing = tbl_pr.find(qn("w:tblBorders"))
    if existing is not None:
        tbl_pr.remove(existing)
    borders = OxmlElement("w:tblBorders")
    for edge in ("top", "left", "bottom", "right", "insideH", "insideV"):
        element = OxmlElement(f"w:{edge}")
        element.set(qn("w:val"), "nil")
        borders.append(element)
    tbl_pr.insert_element_before(
        borders, "w:shd", "w:tblLayout", "w:tblCellMar", "w:tblLook",
        "w:tblCaption", "w:tblDescription")


def mark_header_row(row) -> None:
    tr_pr = row._tr.get_or_add_trPr()
    cant_split = OxmlElement("w:cantSplit")
    cant_split.set(qn("w:val"), "true")
    tr_pr.append(cant_split)
    header = OxmlElement("w:tblHeader")
    header.set(qn("w:val"), "true")
    tr_pr.append(header)


def set_cell_margins(table, top=40, bottom=40, left=70, right=70) -> None:
    tbl_pr = table._tbl.tblPr
    margins = OxmlElement("w:tblCellMar")
    for edge, value in (("top", top), ("left", left), ("bottom", bottom), ("right", right)):
        element = OxmlElement(f"w:{edge}")
        element.set(qn("w:w"), str(value))
        element.set(qn("w:type"), "dxa")
        margins.append(element)
    tbl_pr.append(margins)


def add_paragraph_border(paragraph, edge: str = "bottom", color: str = "DCE2EC", size: int = 6) -> None:
    p_pr = paragraph._p.get_or_add_pPr()
    borders = p_pr.find(qn("w:pBdr"))
    if borders is None:
        borders = OxmlElement("w:pBdr")
        p_pr.append(borders)
    element = OxmlElement(f"w:{edge}")
    element.set(qn("w:val"), "single")
    element.set(qn("w:sz"), str(size))
    element.set(qn("w:space"), "4")
    element.set(qn("w:color"), color)
    borders.append(element)


def add_runs(paragraph, text: str, size: float = 10.5, color: RGBColor | None = None,
             bold_all: bool = False, font: str = BODY_FONT) -> None:
    pattern = re.compile(r"(\*\*.+?\*\*|`[^`\n]+`|\*[^*\n]+\*)")
    for part in pattern.split(text):
        if not part:
            continue
        run = None
        if part.startswith("**") and part.endswith("**") and len(part) > 4:
            run = paragraph.add_run(part[2:-2])
            run.bold = True
        elif part.startswith("`") and part.endswith("`") and len(part) > 2:
            run = paragraph.add_run(part[1:-1])
            set_east_asia(run, CODE_FONT)
            run.font.size = Pt(max(size - 0.5, 7.5))
            run.font.color.rgb = DANGER
            continue
        elif part.startswith("*") and part.endswith("*") and len(part) > 2:
            run = paragraph.add_run(part[1:-1])
            run.italic = True
        else:
            run = paragraph.add_run(part)
        set_east_asia(run, font)
        run.font.size = Pt(size)
        if bold_all:
            run.bold = True
        if color is not None:
            run.font.color.rgb = color


def add_page_field(paragraph) -> None:
    run = paragraph.add_run()
    begin = OxmlElement("w:fldChar")
    begin.set(qn("w:fldCharType"), "begin")
    instr = OxmlElement("w:instrText")
    instr.set(qn("xml:space"), "preserve")
    instr.text = "PAGE"
    end = OxmlElement("w:fldChar")
    end.set(qn("w:fldCharType"), "end")
    run._r.append(begin)
    run._r.append(instr)
    run._r.append(end)
    set_east_asia(run)
    run.font.size = Pt(8.5)
    run.font.color.rgb = MUTED


def visual_len(value: str) -> int:
    plain = re.sub(r"\*\*|`|\*", "", value)
    return sum(2 if ord(ch) > 127 else 1 for ch in plain)


def parse_table(lines: list[str]) -> tuple[list[str], list[list[str]]]:
    rows = []
    for line in lines:
        cells = [cell.strip() for cell in line.strip().strip("|").split("|")]
        rows.append(cells)
    header = rows[0]
    body = [row for row in rows[1:] if not all(re.fullmatch(r":?-{2,}:?", cell or "-") for cell in row)]
    width = len(header)
    normalized = []
    for row in body:
        if len(row) < width:
            row = row + [""] * (width - len(row))
        normalized.append(row[:width])
    return header, normalized


def add_table(doc: Document, header: list[str], body: list[list[str]]) -> None:
    cols = len(header)
    table = doc.add_table(rows=1, cols=cols)
    table.alignment = WD_TABLE_ALIGNMENT.CENTER
    table.autofit = False
    set_table_borders(table)
    set_cell_margins(table)

    lengths = [visual_len(cell) for cell in header]
    for row in body:
        for index, cell in enumerate(row):
            lengths[index] = max(lengths[index], min(visual_len(cell), 30))
    minimum = 10 if cols <= 4 else 9
    weights = [max(minimum, min(length, 30)) for length in lengths]
    total = sum(weights)
    widths = [CONTENT_WIDTH_CM * weight / total for weight in weights]
    font_size = 8.0 if cols >= 5 else 8.6

    for index, width in enumerate(widths):
        table.columns[index].width = Cm(width)

    for index, cell in enumerate(table.rows[0].cells):
        cell.width = Cm(widths[index])
        shade(cell, "2B5CE6")
        cell.vertical_alignment = WD_ALIGN_VERTICAL.CENTER
        paragraph = cell.paragraphs[0]
        paragraph.paragraph_format.space_before = Pt(0)
        paragraph.paragraph_format.space_after = Pt(0)
        paragraph.paragraph_format.line_spacing = 1.05
        add_runs(paragraph, header[index], size=font_size, color=RGBColor(0xFF, 0xFF, 0xFF), bold_all=True)
    mark_header_row(table.rows[0])

    for row_index, values in enumerate(body):
        row = table.add_row()
        tr_pr = row._tr.get_or_add_trPr()
        tr_pr.append(OxmlElement("w:cantSplit"))
        for col_index, value in enumerate(values):
            cell = row.cells[col_index]
            cell.width = Cm(widths[col_index])
            if row_index % 2 == 1:
                shade(cell, "F6F8FC")
            cell.vertical_alignment = WD_ALIGN_VERTICAL.TOP
            paragraph = cell.paragraphs[0]
            paragraph.paragraph_format.space_before = Pt(0)
            paragraph.paragraph_format.space_after = Pt(0)
            paragraph.paragraph_format.line_spacing = 1.08
            add_runs(paragraph, value, size=font_size)
    doc.add_paragraph().paragraph_format.space_after = Pt(4)


def add_code_block(doc: Document, lines: list[str]) -> None:
    table = doc.add_table(rows=1, cols=1)
    table.alignment = WD_TABLE_ALIGNMENT.CENTER
    table.autofit = False
    set_table_borders(table, color="E5E7EB", size=4)
    set_cell_margins(table, top=80, bottom=80, left=120, right=120)
    table.columns[0].width = Cm(CONTENT_WIDTH_CM)
    cell = table.rows[0].cells[0]
    cell.width = Cm(CONTENT_WIDTH_CM)
    shade(cell, "F6F8FA")
    cell.paragraphs[0].text = ""
    for line_index, line in enumerate(lines):
        paragraph = cell.paragraphs[0] if line_index == 0 else cell.add_paragraph()
        paragraph.paragraph_format.space_before = Pt(0)
        paragraph.paragraph_format.space_after = Pt(0)
        paragraph.paragraph_format.line_spacing = 1.0
        run = paragraph.add_run(line if line else " ")
        set_east_asia(run, CODE_FONT)
        run.font.size = Pt(8.2)
        run.font.color.rgb = INK
    doc.add_paragraph().paragraph_format.space_after = Pt(4)


def add_cover(doc: Document, title: str, meta_lines: list[str]) -> None:
    section = doc.sections[0]
    for _ in range(3):
        doc.add_paragraph()

    label = doc.add_paragraph()
    label.paragraph_format.space_after = Pt(10)
    run = label.add_run("PRODUCT REQUIREMENTS DOCUMENT")
    set_east_asia(run, "Arial")
    run.font.size = Pt(9)
    run.bold = True
    run.font.color.rgb = MUTED
    spacing = OxmlElement("w:spacing")
    spacing.set(qn("w:val"), "40")
    run._r.get_or_add_rPr().append(spacing)

    heading = doc.add_paragraph()
    heading.paragraph_format.space_after = Pt(6)
    run = heading.add_run(title)
    set_east_asia(run)
    run.font.size = Pt(30)
    run.bold = True
    run.font.color.rgb = INK

    subtitle = doc.add_paragraph()
    subtitle.paragraph_format.space_after = Pt(18)
    run = subtitle.add_run("v1.1 · 真实收发版")
    set_east_asia(run)
    run.font.size = Pt(16)
    run.font.color.rgb = PRIMARY

    rule = doc.add_paragraph()
    rule.paragraph_format.space_after = Pt(18)
    add_paragraph_border(rule, "bottom", color="2B5CE6", size=12)

    pairs = []
    for line in meta_lines:
        key, _, value = line.partition("：")
        pairs.append((key.strip(), value.strip()))
    pairs.append(("密级", "内部资料"))

    table = doc.add_table(rows=0, cols=2)
    table.autofit = False
    set_table_borders(table, color="E8ECF4", size=4)
    set_cell_margins(table, top=55, bottom=55, left=90, right=90)
    table.columns[0].width = Cm(3.4)
    table.columns[1].width = Cm(13.2)
    for index, (key, value) in enumerate(pairs):
        row = table.add_row()
        left, right = row.cells
        left.width = Cm(3.4)
        right.width = Cm(13.2)
        shade(left, "F3F6FC")
        left.paragraphs[0].paragraph_format.space_after = Pt(0)
        right.paragraphs[0].paragraph_format.space_after = Pt(0)
        add_runs(left.paragraphs[0], key, size=9.5, color=MUTED, bold_all=True)
        add_runs(right.paragraphs[0], value, size=9.5)

    for _ in range(3):
        doc.add_paragraph()

    note = doc.add_paragraph()
    note.paragraph_format.space_before = Pt(120)
    note.paragraph_format.space_after = Pt(0)
    add_runs(note, "内部资料 · 请勿外传", size=9, color=MUTED)
    note2 = doc.add_paragraph()
    add_runs(note2, "基于 2026-10-19 工作区代码审阅撰写", size=9, color=MUTED)
    doc.add_page_break()
    section.different_first_page_header_footer = True


def set_style_font(style, font: str = BODY_FONT) -> None:
    r_pr = style.element.get_or_add_rPr()
    r_fonts = r_pr.find(qn("w:rFonts"))
    if r_fonts is None:
        r_fonts = OxmlElement("w:rFonts")
        r_pr.append(r_fonts)
    r_fonts.set(qn("w:eastAsia"), font)
    r_fonts.set(qn("w:ascii"), font)
    r_fonts.set(qn("w:hAnsi"), font)


def setup_styles(doc: Document) -> None:
    normal = doc.styles["Normal"]
    normal.font.name = BODY_FONT
    normal.font.size = Pt(10.5)
    normal.font.color.rgb = INK
    set_style_font(normal)
    normal.paragraph_format.line_spacing_rule = WD_LINE_SPACING.MULTIPLE
    normal.paragraph_format.line_spacing = 1.35
    normal.paragraph_format.space_after = Pt(6)

    for name, size, color, before, after in (
        ("Heading 1", 18, INK, 20, 8),
        ("Heading 2", 13.5, PRIMARY, 14, 5),
    ):
        style = doc.styles[name]
        style.font.name = BODY_FONT
        style.font.size = Pt(size)
        style.font.bold = True
        style.font.color.rgb = color
        set_style_font(style)
        style.paragraph_format.space_before = Pt(before)
        style.paragraph_format.space_after = Pt(after)
        style.paragraph_format.keep_with_next = True


def setup_header_footer(doc: Document) -> None:
    section = doc.sections[0]
    header = section.header
    paragraph = header.paragraphs[0]
    paragraph.alignment = WD_ALIGN_PARAGRAPH.RIGHT
    add_runs(paragraph, "PureMail · 产品需求文档（PRD）", size=8.5, color=MUTED)
    add_paragraph_border(paragraph, "bottom", color="E5E7EB", size=4)

    footer = section.footer
    paragraph = footer.paragraphs[0]
    paragraph.alignment = WD_ALIGN_PARAGRAPH.RIGHT
    paragraph.paragraph_format.space_before = Pt(0)
    paragraph.paragraph_format.space_after = Pt(0)
    add_runs(paragraph, "第 ", size=8.5, color=MUTED)
    add_page_field(paragraph)
    add_runs(paragraph, " 页", size=8.5, color=MUTED)


def main() -> None:
    raw = SOURCE.read_text(encoding="utf-8")
    lines = raw.splitlines()

    blocks: list[tuple] = []
    index = 0
    while index < len(lines):
        stripped = lines[index].strip()
        if not stripped:
            index += 1
            continue
        if stripped.startswith("```"):
            index += 1
            buffer = []
            while index < len(lines) and not lines[index].strip().startswith("```"):
                buffer.append(lines[index])
                index += 1
            index += 1
            blocks.append(("code", buffer))
            continue
        if stripped.startswith("|"):
            buffer = []
            while index < len(lines) and lines[index].strip().startswith("|"):
                buffer.append(lines[index])
                index += 1
            blocks.append(("table", buffer))
            continue
        heading = re.match(r"^(#{1,4})\s+(.*)$", stripped)
        if heading:
            blocks.append(("h", len(heading.group(1)), heading.group(2).strip()))
            index += 1
            continue
        if stripped == "---":
            blocks.append(("hr",))
            index += 1
            continue
        if stripped.startswith(">"):
            buffer = []
            while index < len(lines) and lines[index].strip().startswith(">"):
                buffer.append(lines[index].strip()[1:].strip())
                index += 1
            blocks.append(("quote", buffer))
            continue
        check = re.match(r"^- \[[ xX]\]\s+(.*)$", stripped)
        if check:
            blocks.append(("check", check.group(1).strip()))
            index += 1
            continue
        if stripped.startswith("- "):
            buffer = []
            while index < len(lines):
                current = lines[index].strip()
                if not current.startswith("- ") or current.startswith("- ["):
                    break
                buffer.append(current[2:].strip())
                index += 1
            blocks.append(("ul", buffer))
            continue
        numbered = re.match(r"^\d+\.\s+(.*)$", stripped)
        if numbered:
            buffer = []
            while index < len(lines):
                match = re.match(r"^\d+\.\s+(.*)$", lines[index].strip())
                if not match:
                    break
                buffer.append(match.group(1).strip())
                index += 1
            blocks.append(("ol", buffer))
            continue

        buffer = []
        while index < len(lines):
            current = lines[index].strip()
            if (not current or current.startswith("#") or current.startswith("|")
                    or current.startswith("```") or current == "---"
                    or current.startswith(">") or current.startswith("- ")
                    or re.match(r"^\d+\.\s+", current)):
                break
            buffer.append(current)
            index += 1
        blocks.append(("p", " ".join(buffer)))

    title_block = blocks[0]
    cover_title = title_block[2] if title_block[0] == "h" else "PureMail 产品需求文档（PRD）"
    meta_lines: list[str] = []
    cursor = 1
    while cursor < len(blocks) and not (blocks[cursor][0] == "hr"):
        if blocks[cursor][0] == "quote":
            meta_lines.extend(blocks[cursor][1])
        cursor += 1

    doc = Document()
    setup_styles(doc)
    section = doc.sections[0]
    section.page_width = Cm(21)
    section.page_height = Cm(29.7)
    section.top_margin = Cm(2.2)
    section.bottom_margin = Cm(2.0)
    section.left_margin = Cm(2.2)
    section.right_margin = Cm(2.2)
    section.header_distance = Cm(1.1)
    section.footer_distance = Cm(1.0)

    add_cover(doc, cover_title, meta_lines)
    setup_header_footer(doc)

    skip_hr = True
    for block in blocks[cursor:]:
        kind = block[0]
        if kind == "h":
            level = block[1]
            text = block[2]
            if level == 1:
                continue
            if level == 2:
                doc.add_heading(text, level=1)
            elif level == 3:
                doc.add_heading(text, level=2)
            else:
                paragraph = doc.add_paragraph()
                add_runs(paragraph, text, size=11, bold_all=True)
        elif kind == "hr":
            if skip_hr:
                skip_hr = False
                continue
            rule = doc.add_paragraph()
            rule.paragraph_format.space_before = Pt(4)
            rule.paragraph_format.space_after = Pt(8)
            add_paragraph_border(rule, "bottom", color="E5E7EB", size=6)
        elif kind == "table":
            header, body = parse_table(block[1])
            if header:
                add_table(doc, header, body)
        elif kind == "code":
            add_code_block(doc, block[1])
        elif kind == "quote":
            paragraph = doc.add_paragraph()
            paragraph.paragraph_format.left_indent = Cm(0.5)
            add_paragraph_border(paragraph, "left", color="2B5CE6", size=12)
            paragraph.paragraph_format.space_before = Pt(2)
            add_runs(paragraph, " ".join(block[1]), size=10, color=MUTED)
        elif kind == "ul":
            for item in block[1]:
                paragraph = doc.add_paragraph()
                paragraph.paragraph_format.left_indent = Cm(0.72)
                paragraph.paragraph_format.first_line_indent = Cm(-0.42)
                paragraph.paragraph_format.space_after = Pt(3)
                add_runs(paragraph, "•  ")
                add_runs(paragraph, item)
        elif kind == "ol":
            for number, item in enumerate(block[1], start=1):
                paragraph = doc.add_paragraph()
                paragraph.paragraph_format.left_indent = Cm(0.86)
                paragraph.paragraph_format.first_line_indent = Cm(-0.52)
                paragraph.paragraph_format.space_after = Pt(3)
                add_runs(paragraph, f"{number}.  ", color=PRIMARY, bold_all=True)
                add_runs(paragraph, item)
        elif kind == "check":
            paragraph = doc.add_paragraph()
            paragraph.paragraph_format.left_indent = Cm(0.72)
            paragraph.paragraph_format.first_line_indent = Cm(-0.42)
            paragraph.paragraph_format.space_after = Pt(3)
            add_runs(paragraph, "☐  ")
            add_runs(paragraph, block[1])
        elif kind == "p":
            paragraph = doc.add_paragraph()
            if block[1].startswith("**") and block[1].endswith("**"):
                paragraph.paragraph_format.keep_with_next = True
            add_runs(paragraph, block[1])

    props = doc.core_properties
    props.title = "PureMail 产品需求文档（PRD）"
    props.subject = "PureMail v1.1 真实收发版"
    props.author = "PureMail 产品团队"
    props.keywords = "PureMail, HarmonyOS, 邮箱, PRD"
    props.comments = "基于 2026-10-19 代码审阅撰写"

    OUTPUT.parent.mkdir(parents=True, exist_ok=True)
    doc.save(OUTPUT)
    print(f"saved: {OUTPUT}")


if __name__ == "__main__":
    main()
