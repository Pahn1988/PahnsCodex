#!/usr/bin/env python3
"""Compile reviewed, offline UI translations into one catalog per client language."""
from pathlib import Path
import json

ROOT = Path(__file__).resolve().parents[1]
LOCALES = ('deDE','ruRU','frFR','esES','itIT','ptBR','koKR','zhCN','zhTW')

def compile_catalogs():
    keys = set(json.loads((ROOT/'tools/localization_keys.json').read_text()))
    catalogs = {locale:{} for locale in LOCALES}
    for line in (ROOT/'tools/localization_translations.tsv').read_text().splitlines():
        parts = line.split('|')
        if len(parts) != 10: raise ValueError('Expected English key and nine translations')
        for locale,value in zip(LOCALES,parts[1:]): catalogs[locale][parts[0]]=value
    for line in (ROOT/'tools/localization_de_ru.tsv').read_text().splitlines():
        key,german,russian=line.split('|')
        if key in keys:
            catalogs['deDE'][key]=german; catalogs['ruRU'][key]=russian
    target=ROOT/'PahnsCodex/Locales'; target.mkdir(exist_ok=True)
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
        catalogs[locale]=strings={key:value for key,value in strings.items() if key in keys}
        condition='PC.locale ~= "'+locale+'"'
        if locale=='esES': condition+=' and PC.locale ~= "esMX"'
        lines=['local _, PC = ...','if '+condition+' then return end','local L = PC.LocaleStrings','']
        lines += ['L['+json.dumps(key,ensure_ascii=False)+'] = '+json.dumps(value,ensure_ascii=False)
                  for key,value in sorted(strings.items())]
        (target/(locale+'.lua')).write_text('\n'.join(lines)+'\n')
    return {locale:len(strings) for locale,strings in catalogs.items()}

if __name__=='__main__': print(json.dumps(compile_catalogs(),indent=2))
