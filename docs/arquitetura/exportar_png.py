"""Exporta cada página do .drawio para PNG (usa o viewer do draw.io e o Chrome/Edge em modo headless; precisa de internet).
Uso: python docs/arquitetura/exportar_png.py   ->  solidarytech-aws-1.png, solidarytech-aws-2.png
"""
import json
import re
from html import escape
import subprocess
from pathlib import Path

HERE = Path(__file__).parent
BROWSERS = [r"C:\Program Files\Google\Chrome\Application\chrome.exe", r"C:\Program Files (x86)\Microsoft\Edge\Application\msedge.exe"]


def main():
    src = (HERE / "solidarytech-aws.drawio").read_text(encoding="utf-8")
    pages = re.findall(r"<diagram .*?</diagram>", src, flags=re.S)
    browser = next(b for b in BROWSERS if Path(b).exists())
    for n, page in enumerate(pages, 1):
        xml = f'<mxfile host="x">{page}</mxfile>'
        cfg = json.dumps({"highlight": "#0000ff", "nav": False, "resize": False, "toolbar": "", "xml": xml})
        attr = escape(cfg, quote=True)
        div = '<div class="mxgraph" style="width:2200px;height:1300px" data-mxgraph="' + attr + '"></div>'
        html = ("<!doctype html><html><head><meta charset='utf-8'><style>body{margin:0;background:#fff}</style></head><body>"
                + div + "<script src='https://viewer.diagrams.net/js/viewer-static.min.js'></script></body></html>")
        tmp = HERE / f"_tmp{n}.html"
        tmp.write_text(html, encoding="utf-8")
        out = HERE / f"solidarytech-aws-{n}.png"
        subprocess.run([browser, "--headless=new", "--disable-gpu", "--hide-scrollbars", "--virtual-time-budget=15000",
                        "--window-size=2200,1300", f"--screenshot={out}", tmp.as_uri()], check=True, timeout=120)  # nosec B603
        tmp.unlink()
        print("OK:", out.name)


if __name__ == "__main__":
    main()
