"""Validate complete manifests, safe translation formats and retained legal files."""
from pathlib import Path
import json,re,sys,unittest
sys.path.insert(0,str(Path(__file__).resolve().parents[1]/'tools'))
from compile_locales import LOCALES, read_catalogs, compile_catalogs
from lupa.lua51 import LuaRuntime
ROOT=Path(__file__).resolve().parents[1]
ADDON=ROOT/'PahnsCodex'
FORMATS=re.compile(r'%(?:\d+\$)?[-+#0 ]*\d*(?:\.\d+)?[cdeEfgGiouxXqs%]')

class LocalizationAndLayout(unittest.TestCase):
    def test_install_root_only_contains_entrypoint_and_license(self):
        self.assertEqual({p.name for p in ADDON.iterdir() if p.is_file()}, {'PahnsCodex.toc','LICENSE'})
    def test_no_old_runtime_copies(self):
        moves=json.loads((ROOT/'tools/file_layout.json').read_text())
        for old,new in moves.items():
            self.assertFalse((ADDON/old).exists(),old)
            self.assertTrue((ADDON/new).is_file(),new)
        for name in ('Journal', 'DungeonGuide', 'ForeverNPCs'):
            self.assertFalse((ADDON/'Data'/f'{name}.lua').exists())
    def test_translation_reproduction(self):
        old={p.name:p.read_bytes() for p in (ADDON/'Locales').glob('*.lua')}
        counts=compile_catalogs()
        self.assertEqual(set(old),{lang+'.lua' for lang in LOCALES})
        for lang,count in counts.items():
            lines=old[lang+'.lua'].decode().splitlines()
            keys=[json.loads(line[2:].split('] = ',1)[0]) for line in lines if line.startswith('L[')]
            self.assertEqual(len(keys),len(set(keys)),lang)
            self.assertEqual(len(keys),count,lang)
        self.assertEqual(old,{p.name:p.read_bytes() for p in (ADDON/'Locales').glob('*.lua')})
    def test_only_active_catalog_is_retained_and_formats_work(self):
        keys=json.loads((ROOT/'tools/localization_keys.json').read_text())
        catalogs=read_catalogs()
        for locale in ['enUS','enGB','deDE','ruRU','frFR','esES','esMX','itIT','ptBR','koKR','zhCN','zhTW']:
            vm=LuaRuntime(unpack_returned_tuples=True)
            vm.execute('PC={};GetLocale=function()return "'+locale+'"end;assert(loadfile("PahnsCodex/Core/Localization.lua"))("PahnsCodex",PC)')
            for path in sorted((ADDON/'Locales').glob('*.lua')):
                vm.execute('assert(loadfile('+json.dumps(str(path))+'))("PahnsCodex",PC)')
            strings=vm.globals().PC.LocaleStrings
            catalog={'esMX':'esES','enGB':'enUS'}.get(locale,locale)
            self.assertEqual(vm.globals().PC.catalogLocale,catalog)
            reviewed=catalogs.get(catalog,{})
            self.assertEqual(dict(strings.items()),{k:v for k,v in reviewed.items() if k!=v},locale)
            translate=vm.globals().PC.Translate
            for key in keys:
                self.assertEqual(translate(key),reviewed.get(key,key),(locale,key))
            for key,translated in strings.items():
                self.assertIn(key,keys)
                self.assertEqual(FORMATS.findall(key),FORMATS.findall(translated),(locale,key))
                args=[1 if spec[-1]!='s' else 'test' for spec in FORMATS.findall(key) if spec!='%%']
                vm.eval('string.format')(translated,*args)
            for key in ['Quests','Recipes','Settings','Profession ranks','Profession cooldowns','Quest objectives','Only in the current zone','Show on map']:
                if locale not in ['enUS','enGB']:self.assertIn(key,reviewed,locale)
    def test_german_russian_complete(self):
        keys=json.loads((ROOT/'tools/localization_keys.json').read_text())
        catalogs=read_catalogs()
        for locale in ['deDE','ruRU']:
            self.assertEqual(set(keys),set(catalogs[locale]),locale)
    def test_labels_shared_across_professions_and_regions(self):
        lines=(ADDON/'Data/RecipeCategories.lua').read_text().splitlines()
        labels=[line.rsplit(',{',1)[0] for line in lines if line.startswith('group(')]
        self.assertGreater(len(labels),0)
        self.assertEqual(len(labels),len(set(labels)))
        rooms=(ADDON/'Data/Dungeons.lua').read_text()
        self.assertNotIn('esMX=',rooms)
        self.assertIn('esES=',rooms)
    def test_no_network_or_native_mutation_in_locale_loader(self):
        source=(ADDON/'Core/Localization.lua').read_text()
        for token in ['http','SetScript','hooksecurefunc','SendAddonMessage','SetLocale','SetCVar','collectgarbage']:
            self.assertNotIn(token,source)
    def test_copyright_files_still_present(self):
        licenses=ADDON/'ThirdParty/Licenses'
        for name in ('AllTheThings-LICENSE.txt','ClassicDB-LICENSE.txt','DonData-LICENSE.txt',
                     'LibProfessionDB-LICENSE.txt','LibQuestDB-LICENSE.txt','MapUtils-LICENSE.txt',
                     'PahnsCodex-Artwork.md','PahnsCodex-original-MIT.txt','WhatsTraining-LICENSE.txt'):
            self.assertTrue((licenses/name).is_file(),name)
            self.assertGreater((licenses/name).stat().st_size,0,name)
        self.assertTrue((ADDON/'ThirdParty/Notices/NOTICE-Fishing.txt').is_file())
        self.assertTrue((ADDON/'ThirdParty/Notices/NOTICE-Fog.txt').is_file())

if __name__=='__main__':unittest.main()
