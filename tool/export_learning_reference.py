"""Export the in-app content without maintaining a second hand-edited copy."""
import argparse
import json
from pathlib import Path

root = Path(__file__).resolve().parents[1]
parser = argparse.ArgumentParser()
parser.add_argument('--output', required=True)
parser.add_argument('--language', choices=['ru', 'en'], default='ru')
args = parser.parse_args()
catalog = json.loads((root / 'assets/guide/catalog.json').read_text(encoding='utf-8'))
parts = ['# Ostinato — Learning reference\n\nGenerated from assets/guide. Edit the source articles.\n']
for article in catalog['articles']:
    text = (root / f"assets/guide/{args.language}/{article['id']}.md").read_text(encoding='utf-8')
    parts.append(text)
Path(args.output).write_text('\n\n'.join(parts), encoding='utf-8')
