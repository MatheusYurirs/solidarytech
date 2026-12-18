"""Monta o relatório em PDF a partir dos documentos do repositório.
Uso: python docs/relatorio/build.py   (precisa de `pip install markdown` e do Chrome ou Edge)
Saída: docs/relatorio/relatorio-previa.pdf
"""
import re
import shutil
import subprocess
import sys
from pathlib import Path

import markdown

HERE = Path(__file__).parent
DOCS = HERE.parent

# (arquivo, título da seção). Os documentos de domínio têm o próprio "# Título": vira "# N. Título".
PARTS = [
    (HERE / "00-capa.md", None),
    (HERE / "01-arquitetura.md", None),
    (DOCS / "arquitetura" / "README.md", "1.1 Diagramas da arquitetura"),
    (HERE / "02-fundacao.md", None),
    (DOCS / "sre" / "README.md", "3. SRE: SLI, SLO e SLA"),
    (DOCS / "finops" / "README.md", "4. FinOps: tags, rightsizing e forecast"),
    (DOCS / "dr" / "README.md", "5. Segurança e Disaster Recovery (PCN)"),
    (DOCS / "itsm" / "README.md", "6. ITSM e AIOps"),
    (HERE / "07-evidencias.md", None),
]


def load(path, title):
    text = path.read_text(encoding="utf-8")
    if title:
        text = re.sub(r"^# .*$", "# " + title, text, count=1, flags=re.M)
    if path.parent.name == "arquitetura":  # imagens relativas e sem a parte interna do CI
        text = text.replace("](solidarytech-aws-", "](../arquitetura/solidarytech-aws-")
        text = text.split("## 7. Pré-requisitos")[0]
        text = re.sub(r"(?m)^> Para regenerar.*\n(^>.*\n)*", "", text)
    text = text.replace("- [ ] ", "- ☐ ").replace("- [x] ", "- ☑ ")  # caixas de seleção legíveis no PDF
    return text


def main():
    body = "\n\n<div class='pb'></div>\n\n".join(load(p, t) for p, t in PARTS)
    html = markdown.markdown(body, extensions=["tables", "fenced_code", "sane_lists"])
    html = re.sub(r'<p>(<img [^>]*solidarytech-aws-[^>]*>)</p>', r'<div class="land">\1</div>', html)
    html = re.sub(r'<pre><code class="language-mermaid">(.*?)</code></pre>',
                  r'<pre class="mermaid">\1</pre>', html, flags=re.S)
    css = """
    body{font-family:Segoe UI,Arial,sans-serif;font-size:10.5pt;line-height:1.45;color:#1b1f23;max-width:none}
    h1{font-size:20pt;border-bottom:2px solid #2d6a4f;padding-bottom:4px;color:#1b4332}
    h2{font-size:14pt;color:#2d6a4f;margin-top:18px} h3{font-size:12pt}
    table{border-collapse:collapse;width:100%;margin:8px 0;font-size:9.5pt}
    th,td{border:1px solid #c9d1d9;padding:4px 6px;vertical-align:top} th{background:#e8f3ee}
    code{background:#f2f4f6;padding:1px 3px;border-radius:3px;font-size:9pt}
    pre{background:#f2f4f6;padding:8px;border-radius:4px;font-size:8.5pt;white-space:pre-wrap}
    pre.mermaid{background:#fff;text-align:center;page-break-inside:avoid}pre.mermaid svg{max-width:100%;max-height:225mm;height:auto}
    blockquote{border-left:4px solid #95d5b2;margin:8px 0;padding:2px 10px;background:#f6fbf8}
    h1,h2,h3{page-break-after:avoid} img{max-width:100%;height:auto}
    .land{page:land;page-break-before:always;page-break-after:always;text-align:center}
    .land img{width:100%}
    .pb{page-break-after:always} tr,pre,img{page-break-inside:avoid}
    @page{size:A4;margin:16mm 14mm} @page land{size:A4 landscape;margin:8mm}
    """
    page = ("<!doctype html><html lang='pt-BR'><head><meta charset='utf-8'><style>" + css + "</style></head><body>"
            + html + "<script type='module'>import mermaid from "
            "'https://cdn.jsdelivr.net/npm/mermaid@11/dist/mermaid.esm.min.mjs';"
            "mermaid.initialize({startOnLoad:true});</script></body></html>")
    out_html = HERE / "relatorio-previa.html"
    out_html.write_text(page, encoding="utf-8")
    browser = next((b for b in (
        r"C:\Program Files\Google\Chrome\Application\chrome.exe",
        r"C:\Program Files (x86)\Microsoft\Edge\Application\msedge.exe",
        shutil.which("chrome") or "", shutil.which("chromium") or "") if b and Path(b).exists()), None)
    if not browser:
        sys.exit("Chrome/Edge não encontrado: abra relatorio-previa.html e imprima em PDF.")
    pdf = HERE / "relatorio-previa.pdf"
    subprocess.run([browser, "--headless=new", "--disable-gpu", "--no-pdf-header-footer",
                    "--virtual-time-budget=20000", f"--print-to-pdf={pdf}", out_html.as_uri()],
                   check=True, timeout=120)  # nosec B603
    print("OK:", pdf)


if __name__ == "__main__":
    main()
