#!/usr/bin/env python3
"""Compile reviewed, offline UI translations into one catalog per client language."""
from pathlib import Path
import json

ROOT = Path(__file__).resolve().parents[1]
LOCALES = ('deDE','ruRU','frFR','esES','itIT','ptBR','koKR','zhCN','zhTW')

def read_catalogs():
    keys = set(json.loads((ROOT/'tools/localization_keys.json').read_text()))
    catalogs = {locale:{} for locale in LOCALES}
    for filename, languages in [('localization_translations.tsv', LOCALES),
                                ('localization_de_ru.tsv', ('deDE','ruRU'))]:
        for line in (ROOT/'tools'/filename).read_text().splitlines():
            key, *values = line.split('|')
            if not key or len(values) != len(languages) or not all(values):
                raise ValueError(f'Invalid translation row in {filename}: {key!r}')
            for locale, value in zip(languages, values):
                if key in catalogs[locale]:
                    raise ValueError(f'Duplicate translation for {locale}: {key!r}')
                catalogs[locale][key] = value
    for locale,strings in catalogs.items():
        # A few labels are assembled with a suffix or a leading separator in
        # the existing UI. Reuse the same translated word in these static rows.
        for key in keys:
            if key in strings: continue
            word=key.strip()
            separator=' · ' if word.startswith('· ') else ''
            if separator: word=word[2:]
            colon=word.endswith(':')
            if colon: word=word[:-1]
            if word in strings:
                leading=key[:len(key)-len(key.lstrip())]
                trailing=key[len(key.rstrip()):]
                strings[key]=(separator or leading)+strings[word]+(':' if colon else '')+trailing
        catalogs[locale]={key:value for key,value in strings.items() if key in keys}
    return catalogs

def compile_catalogs():
    catalogs=read_catalogs()
    target=ROOT/'PahnsCodex/Locales'; target.mkdir(exist_ok=True)
    counts={}
    for locale,strings in catalogs.items():
        # An identical translation already resolves to the English key.
        entries=sorted((key,value) for key,value in strings.items() if key != value)
        counts[locale]=len(entries)
        condition='PC.catalogLocale ~= "'+locale+'"'
        lines=['local _, PC = ...','if '+condition+' then return end','local L = PC.LocaleStrings','']
        lines += ['L['+json.dumps(key,ensure_ascii=False)+'] = '+json.dumps(value,ensure_ascii=False)
                  for key,value in entries]
        (target/(locale+'.lua')).write_text('\n'.join(lines)+'\n')
    return counts

if __name__=='__main__': print(json.dumps(compile_catalogs(),indent=2))
