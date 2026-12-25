#!/usr/bin/env python3
"""Builds the public web pages of the app in store/web, in English and Arabic.

    python3 tool/build_web_pages.py           writes the pages
    python3 tool/build_web_pages.py --check   only says which pages are old

Privacy and terms come from assets/translations, the same texts as in the app
(LegalPage). The other pages come from tool/web_pages; there, {{key}} is a text
of the app or one of FACTS. Never edit store/web by hand. After a change of a
text, run this and publish the pages together with the app.
"""
import html
import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / 'store' / 'web'

# The owner fills these in. The script lists the ones that are still in [ ].
FACTS = {
    'app': 'CiroChat',  # exactly the name in the stores
    'company': '[COMPANY NAME]',
    'address': '[COMPANY ADDRESS]',
    'authority_en': '[NAME OF THE AUTHORITY]',
    'authority_ar': '[اسم الجهة المختصة]',
}

LANGUAGES = {
    'en': {'dir': 'ltr', 'folder': '', 'other': 'ar', 'other_name': 'العربية'},
    'ar': {'dir': 'rtl', 'folder': 'ar/', 'other': 'en', 'other_name': 'English'},
}
PAGES = ['index', 'privacy', 'terms', 'support', 'delete-account', 'child-safety']

TEMPLATE = '''<!DOCTYPE html>
<html lang="{lang}" dir="{dir}">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<meta name="color-scheme" content="light dark">
<title>{title}</title>
<style>
:root {{ --bg: #fff; --text: #1c211a; --soft: #586154; --line: #dfe4dc; --link: #2f6a18; }}
@media (prefers-color-scheme: dark) {{
  :root {{ --bg: #141712; --text: #e9ede6; --soft: #a7b0a2; --line: #343a31; --link: #94d376; }}
}}
* {{ box-sizing: border-box; }}
body {{ margin: 0 auto; max-width: 44rem; padding: 0 1.25rem 3rem; background: var(--bg); color: var(--text);
  font: 1.0625rem/1.65 system-ui, -apple-system, "Segoe UI", Roboto, "Noto Sans Arabic", Tahoma, sans-serif;
  overflow-wrap: break-word; }}
a {{ color: var(--link); }}
header {{ display: flex; justify-content: space-between; align-items: center; gap: 1rem;
  padding: .5rem 0; border-bottom: 1px solid var(--line); }}
header a {{ display: inline-block; padding: .6rem 0; text-decoration: none; }}
header a:first-child {{ font-weight: 700; color: var(--text); }}
h1 {{ font-size: 1.75rem; line-height: 1.25; margin: 2rem 0 1rem; }}
h2 {{ font-size: 1.2rem; line-height: 1.4; margin: 2rem 0 .5rem; }}
p, ul, ol {{ margin: .6rem 0; }}
ul, ol {{ padding-inline-start: 1.4rem; }}
li {{ margin: .35rem 0; }}
.soft, footer {{ color: var(--soft); font-size: .95rem; }}
footer {{ margin-top: 3rem; padding-top: 1rem; border-top: 1px solid var(--line); }}
footer a {{ display: inline-block; padding: .5rem 0; margin-inline-end: 1.25rem; }}
</style>
</head>
<body>
<header><a href="index.html">{app}</a><a href="{other_url}" lang="{other}" hreflang="{other}">{other_name}</a></header>
<main>
{body}
</main>
<footer>
<nav>{links}</nav>
<p>{app} · {company}</p>
</footer>
</body>
</html>
'''


def flatten(texts, prefix=''):
    for key, value in texts.items():
        if isinstance(value, dict):
            yield from flatten(value, f'{prefix}{key}.')
        else:
            yield prefix + key, value


def found(pattern, path):
    match = re.search(pattern, (ROOT / path).read_text('utf-8'))
    if not match:
        sys.exit(f'{path} has changed: update tool/build_web_pages.py')
    return match


def link_email(email):
    return f'<a href="mailto:{email}"><bdi>{email}</bdi></a>'


def paragraphs(text):
    """The lines of a text of the app. Lines with "•" become a list."""
    out, points = [], []
    for line in [*text.split('\n'), '']:
        if line.startswith('• '):
            points.append(f'<li>{line[2:]}</li>')
            continue
        if points:
            out.append('<ul>\n' + '\n'.join(points) + '\n</ul>')
            points = []
        if line:
            out.append(f'<p>{line}</p>')
    return '\n'.join(out)


def legal(prefix, texts, email):
    """The same parts in the same order as LegalPage in the app."""
    title_key, sections = found(
        rf"{prefix}\('(\w+)', '{prefix}', (\d+)\)",
        'lib/features/profile/presentation/pages/legal_page.dart',
    ).groups()

    def text(key):
        return html.escape(texts[f'{prefix}_{key}'], quote=False).replace(
            '{email}', link_email(email))

    parts = [
        f'<h1>{html.escape(texts[title_key])}</h1>',
        f'<p class="soft">{text("last_updated")}</p>',
        paragraphs(text('intro')),
    ]
    for i in range(1, int(sections) + 1):
        parts.append(f'<h2>{text(f"sec{i}_title")}</h2>')
        parts.append(paragraphs(text(f'sec{i}_body')))
    return '\n'.join(parts)


def main():
    email = found(r"supportEmail = '([^']+)'",
                  'lib/core/theme/app_constants.dart')[1]
    pages = {}
    for lang, info in LANGUAGES.items():
        texts = dict(flatten(json.loads(
            (ROOT / f'assets/translations/{lang}.json').read_text('utf-8'))))
        values = {k: html.escape(v, quote=False)
                  for k, v in {**texts, **FACTS}.items()}
        values['email'] = link_email(email)
        values['authority'] = values[f'authority_{lang}']

        def fill(source):
            # An unknown key stops the script here.
            return re.sub(r'\{\{([\w.]+)\}\}', lambda m: values[m[1]], source)

        bodies = {}
        for page in PAGES:
            if page in ('privacy', 'terms'):
                bodies[page] = legal(page, texts, email)
            else:
                source = ROOT / f'tool/web_pages/{lang}/{page}.html'
                bodies[page] = fill(source.read_text('utf-8')).strip()
        titles = {p: re.search('<h1>(.*?)</h1>', b)[1] for p, b in bodies.items()}
        links = '\n'.join(f'<a href="{p}.html">{titles[p]}</a>'
                          for p in PAGES if p != 'index')
        for page, body in bodies.items():
            title = titles[page]
            if FACTS['app'] not in title:
                title += f' - {FACTS["app"]}'
            other = info['other']
            up = '../' if info['folder'] else ''
            pages[OUT / f'{info["folder"]}{page}.html'] = TEMPLATE.format(
                lang=lang, title=title, body=body, links=links, other=other,
                other_url=f'{up}{LANGUAGES[other]["folder"]}{page}.html',
                other_name=info['other_name'], dir=info['dir'],
                app=values['app'], company=values['company'])

    old = [p for p, text in pages.items()
           if not p.exists() or p.read_text('utf-8') != text]
    if '--check' in sys.argv:
        if old:
            sys.exit('Old, run tool/build_web_pages.py: '
                     + ', '.join(str(p.relative_to(ROOT)) for p in old))
    else:
        for path in old:
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_text(pages[path], 'utf-8')
        print(f'{len(old)} of {len(pages)} pages written to store/web.')
    # What the owner or the lawyer still has to fill in.
    open_facts = sorted({m for t in pages.values()
                         for m in re.findall(r'\[[^\]\n<>=]+\]', t)})
    if open_facts:
        print('Still to fill in before you publish:', ', '.join(open_facts))


if __name__ == '__main__':
    main()
