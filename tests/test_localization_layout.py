"""Validate complete manifests, safe translation formats and retained legal files."""
from pathlib import Path
import json,re,sys,unittest
sys.path.insert(0,str(Path(__file__).resolve().parents[1]/'tools'))
from compile_locales import compile_catalogs
from lupa.lua51 import LuaRuntime
ROOT=Path(__file__).resolve().parents[1]
ADDON=ROOT/'PahnsCodex'
FORMATS=re.compile(r'%(?:\d+\$)?[-+#0 ]*\d*(?:\.\d+)?[cdeEfgGiouxXqs%]')

class LocalizationAndLayout(unittest.TestCase):
    def test_root_only_contains_entrypoint_and_documents(self):
        self.assertEqual({p.name for p in ADDON.iterdir() if p.is_file()}, {'PahnsCodex.toc','README.md','LICENSE'})
    def test_no_old_runtime_copies(self):
        moves=json.loads((ROOT/'tools/file_layout.json').read_text())
        for old,new in moves.items():
            self.assertFalse((ADDON/old).exists(),old)
            self.assertTrue((ADDON/new).is_file(),new)
        for name in ('Journal', 'DungeonGuide', 'ForeverNPCs'):
            self.assertFalse((ADDON/'Data'/f'{name}.lua').exists())
    def test_translation_reproduction(self):
        old={p.name:p.read_bytes() for p in (ADDON/'Locales').glob('*.lua')}
        compile_catalogs()
        self.assertEqual(old,{p.name:p.read_bytes() for p in (ADDON/'Locales').glob('*.lua')})
    def test_only_active_catalog_is_retained_and_formats_work(self):
        keys=json.loads((ROOT/'tools/localization_keys.json').read_text())
        for locale in ['enUS','enGB','deDE','ruRU','frFR','esES','esMX','itIT','ptBR','koKR','zhCN','zhTW']:
            vm=LuaRuntime(unpack_returned_tuples=True)
            vm.execute('PC={};GetLocale=function()return "'+locale+'"end;assert(loadfile("PahnsCodex/Core/Localization.lua"))("PahnsCodex",PC)')
            for path in sorted((ADDON/'Locales').glob('*.lua')):
                vm.execute('assert(loadfile('+json.dumps(str(path))+'))("PahnsCodex",PC)')
            strings=vm.globals().PC.LocaleStrings
            if locale.startswith('en'):self.assertEqual(len(list(strings.items())),0)
            for key,translated in strings.items():
                self.assertIn(key,keys)
                self.assertEqual(FORMATS.findall(key),FORMATS.findall(translated),(locale,key))
                args=[1 if spec[-1]!='s' else 'test' for spec in FORMATS.findall(key) if spec!='%%']
                vm.eval('string.format')(translated,*args)
            for key in ['Quests','Recipes','Settings','Profession ranks','Profession cooldowns','Quest objectives','Only in the current zone','Show on map']:
                if locale not in ['enUS','enGB']:self.assertIsNotNone(strings[key],(locale,key))
    def test_german_russian_complete(self):
        keys=json.loads((ROOT/'tools/localization_keys.json').read_text())
        for locale in ['deDE','ruRU']:
            vm=LuaRuntime(unpack_returned_tuples=True)
            vm.execute('PC={};GetLocale=function()return "'+locale+'"end;assert(loadfile("PahnsCodex/Core/Localization.lua"))("PahnsCodex",PC);assert(loadfile("PahnsCodex/Locales/'+locale+'.lua"))("PahnsCodex",PC)')
            self.assertEqual(set(keys),set(vm.globals().PC.LocaleStrings.keys()))
    def test_no_network_or_native_mutation_in_locale_loader(self):
        source=(ADDON/'Core/Localization.lua').read_text()
        for token in ['http','SetScript','hooksecurefunc','SendAddonMessage','SetLocale','SetCVar','collectgarbage']:
            self.assertNotIn(token,source)
    def test_copyright_files_still_present(self):
        self.assertEqual(len(list((ADDON/'ThirdParty/Licenses').glob('*'))),8)
        self.assertTrue((ADDON/'ThirdParty/Notices/NOTICE-Fishing.txt').is_file())
        self.assertTrue((ADDON/'ThirdParty/Notices/NOTICE-Fog.txt').is_file())

if __name__=='__main__':unittest.main()
