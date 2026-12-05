import importlib.util
from pathlib import Path
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]
spec = importlib.util.spec_from_file_location('spawnmaster_import',ROOT/'update_spawnmaster.py')
module = importlib.util.module_from_spec(spec)
spec.loader.exec_module(module)

SOURCE = '''[Settings]
Enabled=on
[kaeltwo]
Spawn0=#Black Fang
Spawn1=#Direfang
[kaelshard]
Spawn0=#Another Rare
'''


class SpawnMasterImport(unittest.TestCase):
    def test_preserve_preferences_sounds_and_custom_names(self):
        original = '''; custom settings
[Settings]
Enabled=off
OnSpawnCommand=/beep
[KaelTwo]
Spawn2=#Black Fang
Sound2=rare.mp3
Spawn8=#Mission Boss
Sound20=reserved.mp3
; keep this comment
[OtherZone]
Spawn0=#My Own Rare
'''
        merged,added,zones = module.merge(SOURCE,original)
        ini = module.parse(merged)
        self.assertEqual((added,zones),(2,1))
        self.assertEqual(ini['Settings']['Enabled'],'off')
        self.assertEqual(ini['Settings']['OnSpawnCommand'],'/beep')
        self.assertEqual(ini['KaelTwo']['Sound2'],'rare.mp3')
        self.assertEqual(ini['KaelTwo']['Spawn8'],'#Mission Boss')
        self.assertEqual(ini['KaelTwo']['Spawn21'],'#Direfang')
        self.assertEqual(ini['OtherZone']['Spawn0'],'#My Own Rare')
        self.assertIn('; keep this comment',merged)
        self.assertEqual(module.merge(SOURCE,merged),(merged,0,0))

    def test_windows_newlines_bom_literal_percent_and_unterminated_section(self):
        original = '\ufeff[kaeltwo]\r\nSpawn0=Black Fang\r\nSound0=100%rare.mp3'
        merged,added,zones = module.merge(SOURCE,original)
        self.assertEqual((added,zones),(2,1))
        self.assertTrue(merged.startswith('\ufeff'))
        self.assertNotIn('\n',merged.replace('\r\n',''))
        self.assertEqual(module.parse(merged)['kaeltwo']['Sound0'],'100%rare.mp3')
        self.assertEqual(module.merge(SOURCE,merged),(merged,0,0))

    def test_duplicate_sections_are_rejected(self):
        with self.assertRaises(ValueError):
            module.merge(SOURCE,'[KaelTwo]\nSpawn0=X\n[kaeltwo]\nSpawn1=Y\n')

    def test_backup_dry_run_and_noop(self):
        with tempfile.TemporaryDirectory() as directory:
            source = Path(directory)/'source.ini'; source.write_text(SOURCE)
            target = Path(directory)/'config.ini'; target.write_bytes(b'[Settings]\r\nEnabled=off\r\n')
            target.chmod(0o640)
            original = target.read_bytes()
            self.assertEqual(module.update(source,target,True),(3,2,None))
            self.assertEqual(target.read_bytes(),original)
            added,zones,backup = module.update(source,target)
            self.assertEqual((added,zones),(3,2))
            self.assertEqual(backup.read_bytes(),original)
            self.assertEqual(target.stat().st_mode & 0o777,0o640)
            result = target.read_bytes()
            self.assertEqual(module.update(source,target),(0,0,None))
            self.assertEqual(target.read_bytes(),result)
            self.assertEqual(len(list(Path(directory).glob('*.bak'))),1)

    def test_new_file_uses_bundled_settings(self):
        with tempfile.TemporaryDirectory() as directory:
            source = Path(directory)/'source.ini'; source.write_text(SOURCE)
            target = Path(directory)/'config'/'new.ini'
            self.assertEqual(module.update(source,target),(3,2,None))
            self.assertEqual(target.read_text(),SOURCE)


if __name__ == '__main__':
    unittest.main()
