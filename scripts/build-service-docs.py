#!/usr/bin/env python3
"""Build static ReachKit guides from repository Markdown (stdlib only)."""
from pathlib import Path
import html
import re
import shutil
root = Path(__file__).resolve().parents[1]
site = root / 'Website'
if not site.is_dir():
    raise SystemExit('Run in the public checkout containing Website/')
pages = [('Integration', 'developers', 'Build with ReachKit'), ('Pairing', 'pairing', 'Pairing and app authorization'), ('AIPrompts', 'ai-prompts', 'Prompts for AI assistants')]
links = {f'{source}.md': f'{slug}.html' for source, slug, _ in pages}
def inline(text):
    text = html.escape(text)
    text = re.sub(r'`([^`]+)`', r'<code>\1</code>', text)
    text = re.sub(r'\*\*([^*]+)\*\*', r'<strong>\1</strong>', text)
    return re.sub(r'\[([^\]]+)\]\(([^)]+)\)', lambda m: '<a href="'+links.get(m[2],m[2])+'">'+m[1]+'</a>', text)
def render(text):
    lines = text.splitlines(); out=[]; i=0
    while i<len(lines):
        line=lines[i]
        if not line.strip(): i+=1; continue
        if line.startswith('```'):
            code=[]; i+=1
            while i<len(lines) and not lines[i].startswith('```'): code.append(lines[i]); i+=1
            out.append('<div class="code-block"><button type="button" class="copy-code">Copy</button><pre><code>'+html.escape('\n'.join(code))+'</code></pre></div>'); i+=1
        elif line.startswith('#'):
            level=len(line)-len(line.lstrip('#')); title=line[level:].strip()
            slug=re.sub('[^a-z0-9]+','-',title.lower()).strip('-')
            out.append(f'<h{level} id="{slug}">'+inline(title)+f'</h{level}>'); i+=1
        elif line.startswith('|'):
            rows=[]
            while i<len(lines) and lines[i].startswith('|'):
                if not re.fullmatch(r'[| :\-]+',lines[i]): rows.append([inline(v.strip()) for v in lines[i].strip('|').split('|')])
                i+=1
            out.append('<div class="table-scroll" tabindex="0" aria-label="Service operation reference"><table><thead><tr>'+''.join('<th scope="col">'+v+'</th>' for v in rows[0])+'</tr></thead><tbody>'+''.join('<tr>'+''.join('<td>'+v+'</td>' for v in row)+'</tr>' for row in rows[1:])+'</tbody></table></div>')
        elif re.match(r'^\d+\. ',line):
            entries=[]
            while i<len(lines) and re.match(r'^\d+\. ',lines[i]):
                entry=re.sub(r'^\d+\. ','',lines[i]); i+=1
                while i<len(lines) and lines[i].startswith('   '): entry+=' '+lines[i].strip(); i+=1
                entries.append('<li>'+inline(entry)+'</li>')
            out.append('<ol>'+''.join(entries)+'</ol>')
        else:
            paragraph=[line]; i+=1
            while i<len(lines) and lines[i].strip() and not re.match(r'^(#|```|\||\d+\. )',lines[i]): paragraph.append(lines[i]); i+=1
            out.append('<p>'+inline(' '.join(paragraph))+'</p>')
    return '\n'.join(out)
for source, slug, title in pages:
    document=(root/'Docs/Services'/f'{source}.md').read_text()
    content=render(document)
    toc=''.join('<a href="#'+m[1]+'">'+m[2]+'</a>' for m in re.finditer(r'<h2 id="([^"]+)">(.*?)</h2>',content))
    page=f'''<!doctype html>
<html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>{title} — Reach</title><meta name="description" content="ReachKit native app integration, scoped Mac services, encrypted file transfer and independent app pairing."><link rel="canonical" href="https://timothynice.github.io/reach-remote/{slug}.html"><link rel="icon" href="assets/reach.png"><link rel="stylesheet" href="styles.css"><script src="docs.js" defer></script></head><body><a class="skip" href="#main">Skip to content</a><header class="header wrap"><a class="brand" href="./"><img src="assets/reach.png" width="42" height="42" alt="">REACH</a><nav class="nav" aria-label="Main navigation"><a href="./#download">Download</a><a href="developers.html">Developers</a><a href="ai-prompts.html">AI prompts</a></nav></header><main id="main" class="article developer-doc wrap"><p class="eyebrow">Native apps · Shared connection</p><nav class="doc-links" aria-label="Developer guides"><a href="developers.html">Integration guide</a><a href="pairing.html">Pairing &amp; authorization</a><a href="ai-prompts.html">AI prompts</a></nav><details class="contents"><summary>On this page</summary><nav aria-label="On this page">{toc}</nav></details>{content}<p class="fine">Updated December 9, 2026 · Reach 1.1 · <a href="docs/{source}.md">Plain Markdown</a> · <a href="https://github.com/timothynice/reach-remote/blob/main/Docs/Services/{source}.md">View source</a></p><p role="status" id="copy-status" aria-live="polite"></p></main><footer class="footer"><div class="wrap"><span>Created by Timothy Nice</span><div><a href="./">Reach home</a><a href="privacy.html">Privacy</a><a href="https://github.com/timothynice/reach-remote">Source code</a></div></div></footer></body></html>'''
    (site/f'{slug}.html').write_text(page)
    (site/'docs').mkdir(exist_ok=True)
    shutil.copy2(root/'Docs/Services'/f'{source}.md',site/'docs'/f'{source}.md')
(site/'llms.txt').write_text('''# Reach

> Native remote desktop and ReachKit connection infrastructure for iOS apps controlling Mac apps. Mac host 1.1, macOS 14+, iOS 17+. MIT source. No hosted relay or cloud library sync.

## Guides
- [Integration API](https://timothynice.github.io/reach-remote/docs/Integration.md): Public connection, authorization, transfer APIs and service limits.
- [Pairing](https://timothynice.github.io/reach-remote/docs/Pairing.md): Independent app identities today; shared authorization is future work.
- [AI coding prompts](https://timothynice.github.io/reach-remote/docs/AIPrompts.md): Stud0Gen handoff, new adapters and review prompts.
- [Source](https://github.com/timothynice/reach-remote): Package.swift exports ReachKit.

## Boundaries
Stud0Gen is the only built-in app service. The Stud0Gen UI in Reach is a test interface; its production native iOS app belongs in the Stud0Gen repository. Other apps need reviewed host adapters. No general plugin loader, arbitrary command API or built-in MCP server. Apps currently pair independently; one active client at a time. No automatic device authorization. Custom protocol has no independent security audit.
''')
print('Built three static guides, Markdown references and llms.txt')
