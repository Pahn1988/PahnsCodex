#!/usr/bin/env python3
"""Static data identity, provenance and nonexecuting-parser regressions."""
from pathlib import Path
import hashlib
import sys
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tools"))
import import_journal_data as journal


def fixture(stop_name="Example", encounter=33, instance=36):
    return {1: {"id": "fixture", "name": "Fixture", "instanceID": instance,
                "routes": {1: {"stops": {1: {"id": "fixture:1:1", "kind": "boss",
                    "name": stop_name, "encounterIDs": {1: encounter}}}}}}}


class JournalReferences(unittest.TestCase):
    def test_summon_object_may_contain_an_explicit_encounter_without_becoming_loot_itself(self):
        text='''instanceroot(1,{ -- Fixture
            zoneTextAreaID=555,o(999,{e(33,{ -- Example
                creatureID=444,i(1001),q(9,{i(8888)})
            })})})'''
        records,_=journal.build_records(fixture(),{'fixture.lua':text},{555:{'instanceMapID':36}})
        self.assertEqual(records['fixture']['fixture:1:1']['itemIDs'],[1001])

    def test_own_pooled_area_data_remains_inert_and_readable(self):
        with tempfile.TemporaryDirectory() as folder:
            path=Path(folder)/'areas.lua'
            path.write_text('local T = {}\nT[1]={instanceMapID=36}\nT[2]={[555]=T[1]}\nPC.Data["Areas"]=T[2]\n')
            self.assertEqual(journal.own_table(path,'PC.Data.Areas'),{555:{'instanceMapID':36}})

    def test_unknown_pool_references_and_executable_values_are_rejected(self):
        with self.assertRaises(ValueError):journal.LiteralReader('{value=T[7]}',{}).value()
        with self.assertRaises(ValueError):journal.LiteralReader('{value=run_something()}').value()

    def test_compact_coordinate_constructor_is_parsed_without_executing_lua(self):
        with tempfile.TemporaryDirectory() as folder:
            path=Path(folder)/'points.lua'
            path.write_text('M[1]={__index=pointField,__pahnStaticPoint=true,mapID=37,npcID=123,source="Actual"}\n'
                            'T[1]=setmetatable({0.1,0.2},M[1])\nT[2]={T[1],T[1]}\nPC.Data.Quests=T[2]\n')
            parsed=journal.own_table(path,'PC.Data.Quests')
            self.assertEqual(parsed[1],{'mapID':37,'npcID':123,'source':'Actual','x':.1,'y':.2})
            self.assertIs(parsed[1],parsed[2])
            path.write_text(path.read_text().replace('__index=pointField','__index=run_something()'))
            with self.assertRaises(ValueError):journal.own_table(path,'PC.Data.Quests')
        with self.assertRaises(ValueError):
            journal.LiteralReader('setmetatable({run_something(),.2},M[1])',{}, {1:{'mapID':37}}).value()

    def test_direct_drops_exclude_nested_rewards_and_contents(self):
        text = '''instanceroot(1, { -- Fixture
            zoneTextAreaID=555,
            e(33, { -- Example
                creatureID=444, groups={ i(1001),i(1002,{i(9999)}),
                    q(9,{i(300)}),ach(8,{i(400)}),objective(1,{i(500)}) }
            })
        })'''
        records, stats = journal.build_records(fixture(), {"fixture.lua": text}, {555: {"instanceMapID": 36}})
        record = records["fixture"]["fixture:1:1"]
        self.assertEqual(record["itemIDs"], [1001, 1002])
        self.assertEqual(record["creatureID"], 444)
        self.assertEqual(record["matchedBy"], "encounterID")
        self.assertEqual(stats["matchedRouteBossRecords"], 1)

    def test_comments_strings_and_nested_quest_npcs_are_inert(self):
        text = '''-- e(33,{creatureID=99,i(888)})
            --[=[ instanceroot(9,{e(33,{i(777)})}) ]=]
            local text="e(33,{i(666)})"
            instanceroot(1,{ -- Fixture
              q(5,{ n(444,{ -- Example
                i(999)
              }) })
            })'''
        records, stats = journal.build_records(fixture(), {"fixture.lua": text}, {})
        self.assertEqual(records, {})
        self.assertEqual(stats["unmatchedRouteBossRecords"], 1)

    def test_exact_instance_is_required_even_for_matching_encounter(self):
        text = '''instanceroot(1,{ -- Fixture
            zoneTextAreaID=555,e(33,{ -- Example
              creatureID=444,i(1001)
            }) })'''
        records, _ = journal.build_records(fixture(), {"fixture.lua": text}, {555: {"instanceMapID": 999}})
        self.assertEqual(records, {})

    def test_name_join_is_unique_and_does_not_guess_aliases(self):
        one = '''instanceroot(1,{ -- Fixture
            n(444,{ -- Example
              i(1001)
            }) })'''
        records, _ = journal.build_records(fixture(), {"fixture.lua": one}, {})
        self.assertEqual(records["fixture"]["fixture:1:1"]["matchedBy"], "instance-name")
        records, _ = journal.build_records(fixture(stop_name="The Example"), {"fixture.lua": one}, {})
        self.assertEqual(records, {})
        duplicate = one.replace("n(444", "n(555")
        records, _ = journal.build_records(fixture(), {"one.lua": one, "two.lua": duplicate}, {})
        self.assertEqual(records, {})

    def test_ambiguous_exact_encounter_facts_remain_unknown(self):
        text = '''instanceroot(1,{ -- Fixture
            e(33,{ -- Example
              creatureID=444,i(1001)
            }) })'''
        records, stats = journal.build_records(fixture(), {"one.lua": text, "two.lua": text.replace("444", "555")}, {})
        self.assertEqual(records, {})
        self.assertEqual(stats["ambiguousRouteBossRecords"], 1)

    def test_numeric_id_collision_cannot_override_boss_identity(self):
        text = '''instanceroot(1,{ -- Fixture
            e(33,{ -- Different boss
              creatureID=999,i(9999)
            }),
            e(99,{ -- Example
              creatureID=444,i(1001)
            }) })'''
        records, _ = journal.build_records(fixture(), {"fixture.lua": text}, {})
        record = records["fixture"]["fixture:1:1"]
        self.assertEqual(record["itemIDs"], [1001])
        self.assertEqual(record["creatureID"], 444)
        self.assertEqual(record["matchedBy"], "instance-name")
        self.assertEqual(record["sourceBossID"], 99)
        self.assertEqual(record["sourceIDType"], "ATT-e")
        self.assertNotIn("sourceEncounterID", record)

    def test_exact_npc_identity_matches_a_decorated_source_name(self):
        text = """instanceroot(1,{ -- Fixture
            n(444,{ -- Example <Title>
                i(1001)
            }) })"""
        known={"fixture":{"fixture:1:1":{"creatureID":444}}}
        records,_=journal.build_records(fixture(),{"fixture.lua":text},{},known)
        row=records["fixture"]["fixture:1:1"]
        self.assertEqual(row["itemIDs"],[1001])
        self.assertEqual(row["matchedBy"],"npcID")
        self.assertEqual(row["creatureID"],444)
        self.assertNotIn("sourceBossID",row)

    def test_pinned_npc_name_plus_explicit_source_instance_needs_no_spawn_guess(self):
        text = """instanceroot(1,{ -- Fixture
            n(444,{ -- Example <Title>
                i(1001)
            }) })"""
        records,_=journal.build_records(fixture(),{"fixture.lua":text},{},npc_names={444:"Example"})
        self.assertEqual(records["fixture"]["fixture:1:1"]["itemIDs"],[1001])
        duplicate=text.replace("444","555")
        records,_=journal.build_records(fixture(),{"one.lua":text,"two.lua":duplicate},{},npc_names={444:"Example",555:"Example"})
        self.assertEqual(records,{})
        wrong=text.replace("instanceroot(1,{ -- Fixture","instanceroot(1,{ -- Wrong instance")
        records,_=journal.build_records(fixture(),{"fixture.lua":wrong},{},npc_names={444:"Example"})
        self.assertEqual(records,{})

    def test_verified_whole_instance_context_keeps_wing_identity(self):
        text="""instanceroot(229,{ -- Blackrock Spire
            n(444,{ -- Example
                i(1001)
            }) })"""
        wing=fixture(instance=229)
        wing[1]["name"]="Lower Blackrock Spire"
        records,_=journal.build_records(wing,{"blackrock spire.lua":text},{})
        self.assertEqual(records["fixture"]["fixture:1:1"]["itemIDs"],[1001])
        for filename,source,areas in (
            ("different.lua",text,{}),
            ("blackrock spire.lua",text.replace("-- Blackrock Spire","-- Different place"),{}),
            ("blackrock spire.lua",text.replace("n(444", "zoneTextAreaID=555,n(444"),{555:{"instanceMapID":999}}),
        ):
            rows,_=journal.build_records(wing,{filename:source},areas)
            self.assertEqual(rows,{})

    def test_explicit_group_creatures_share_only_that_encounter_loot(self):
        text="""instanceroot(1,{ -- Fixture
            e(999,{ -- Group encounter
                crs={444,445},i(1001),i(1002)
            }) })"""
        rows,_=journal.build_records(fixture(),{"fixture.lua":text},{},npc_names={444:"Example",445:"Other"})
        row=rows["fixture"]["fixture:1:1"]
        self.assertEqual(row["creatureID"],444)
        self.assertEqual(row["itemIDs"],[1001,1002])
        self.assertTrue(row["sharedEncounterLoot"])
        self.assertEqual(row["sourceCreatureIDs"],[444,445])
        self.assertEqual(row["sourceBossID"],999)
        self.assertNotIn("sourceEncounterID",row)
        rows,_=journal.build_records(fixture(),{"fixture.lua":text},{},npc_names={446:"Example"})
        self.assertEqual(rows,{})

    def test_explicit_common_boss_drops_require_listed_creature(self):
        text="""instanceroot(1,{ -- Fixture
            n(COMMON_BOSS_DROPS,{crs={444,445},i(2001),q(5,{i(9999)})}),
            n(444,{ -- Example
                i(1001)
            }) })"""
        rows,_=journal.build_records(fixture(),{"fixture.lua":text},{},npc_names={444:"Example"})
        row=rows["fixture"]["fixture:1:1"]
        self.assertEqual(row["itemIDs"],[1001,2001])
        self.assertEqual(row["sharedSourceKeys"],["ATT:fixture.lua:shared:COMMON_BOSS_DROPS"])
        only_shared=text[:text.index("            n(444")] + " })"
        rows,_=journal.build_records(fixture(),{"fixture.lua":only_shared},{},npc_names={444:"Example"})
        self.assertEqual(rows["fixture"]["fixture:1:1"]["matchedBy"],"shared-npcID")
        self.assertEqual(rows["fixture"]["fixture:1:1"]["itemIDs"],[2001])
        rows,_=journal.build_records(fixture(),{"fixture.lua":only_shared},{},npc_names={555:"Example"})
        self.assertEqual(rows,{})

    def test_disabled_raid_comments_stay_disabled_even_with_known_npc(self):
        text="""--[=[ instanceroot(1,{ -- Fixture
            n(444,{ -- Example
              i(1001)
            }) }) --]=]"""
        rows,_=journal.build_records(fixture(),{"fixture.lua":text},{},npc_names={444:"Example"})
        self.assertEqual(rows,{})
        text="""instanceroot(1,{ -- Fixture
            n(444,{ -- Example
                i(1001),--[[ Unclear what the loot table will be
                i(9999), --]]
            }) })"""
        rows,_=journal.build_records(fixture(),{"fixture.lua":text},{},npc_names={444:"Example"})
        self.assertEqual(rows["fixture"]["fixture:1:1"]["itemIDs"],[1001])

    def test_generated_literal_reader_rejects_executable_values(self):
        with self.assertRaises(ValueError):
            journal.LiteralReader('{ value=os.execute("must not run") }').value()
        with self.assertRaises(ValueError):
            journal.tokens('--[=[ unterminated')

    def test_changed_source_is_rejected_before_parsing(self):
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            license_data = (ROOT / "PahnsCodex/ThirdParty/Licenses/AllTheThings-LICENSE.txt").read_bytes()
            self.assertEqual(hashlib.sha256(license_data).hexdigest(), journal.LICENSE_HASH)
            (root / "LICENSE").write_bytes(license_data)
            first = next(iter(journal.SOURCE_HASHES))
            (root / first).write_text('error("must never execute")')
            with self.assertRaisesRegex(ValueError, "Unreviewed source bytes"):
                journal.read_sources(root)

    def test_npc_supplement_adds_model_identity_without_loot(self):
        records = {}
        journal.add_npc_references(records, fixture(), {555: {"instanceMapID": 36}},
                                   {444: "Example"}, {444: "555:-1,-1"})
        record = records["fixture"]["fixture:1:1"]
        self.assertEqual(record["creatureID"], 444)
        self.assertEqual(record["itemIDs"], [])
        self.assertTrue(record["lootUnavailable"])
        self.assertEqual(record["creatureSourceKey"], "LibQuestDB:npc:444")

    def test_npc_supplement_rejects_ambiguous_or_wrong_instance(self):
        for areas, names, spawns in (
            ({555: {"instanceMapID": 999}}, {444: "Example"}, {444: "555:-1,-1"}),
            ({555: {"instanceMapID": 36}}, {444: "Example", 445: "Example"}, {444: "555:-1,-1", 445: "555:-1,-1"}),
            ({555: {"instanceMapID": 36}}, {444: "The Example"}, {444: "555:-1,-1"}),
        ):
            records = {}
            journal.add_npc_references(records, fixture(), areas, names, spawns)
            self.assertEqual(records, {})

    def test_npc_supplement_keeps_existing_att_creature_and_loot(self):
        original = {"creatureID": 888, "itemIDs": [1001], "reference": True}
        records = {"fixture": {"fixture:1:1": original}}
        journal.add_npc_references(records, fixture(), {555: {"instanceMapID": 36}},
                                   {444: "Example"}, {444: "555:-1,-1"})
        self.assertEqual(original, {"creatureID": 888, "itemIDs": [1001], "reference": True})

    def test_generated_reference_ids_and_known_examples(self):
        path = ROOT / "PahnsCodex/Data/DungeonGuide.lua"
        records = journal.own_table(path, "PC.Data.JournalBosses")
        catalog = journal.own_table(path, "PC.Data.JournalCatalog")
        self.assertEqual(catalog["revision"], journal.REVISION)
        self.assertEqual(catalog["files"], journal.SOURCE_HASHES)
        self.assertFalse(catalog["completeLootCatalog"])
        self.assertFalse(catalog["verifiedInClient"])
        dungeons = journal.own_table(ROOT / "PahnsCodex/Data/Dungeons.lua", "PC.DungeonData")["dungeons"]
        stop_index = {d["id"]: {s["id"]: s for r in d["routes"].values() for s in r["stops"].values()}
                      for d in dungeons.values()}
        count = 0
        for dungeon_id, bosses in records.items():
            for stop_id, record in bosses.items():
                count += 1
                stop = stop_index[dungeon_id][stop_id]
                self.assertEqual(record["name"], stop["name"])
                self.assertTrue(record["reference"])
                self.assertTrue(record["unfilteredReference"])
                self.assertIn(record["sourceFile"], set(journal.SOURCE_HASHES) | set(journal.QUESTDB_HASHES))
                if record["matchedBy"] == "encounterID":
                    self.assertIn(record["sourceBossID"], stop["encounterIDs"].values())
                if record.get("creatureID"):
                    self.assertGreater(record["creatureID"], 0)
                values = list(record["itemIDs"].values())
                self.assertEqual(values, sorted(set(values)))
                self.assertTrue(all(isinstance(item, int) and item > 0 for item in values))
        self.assertEqual(count, 339)
        self.assertEqual(catalog["stats"]["unmatchedRouteBossRecords"], 32)
        self.assertEqual(catalog["stats"]["withLoot"], 276)
        self.assertEqual(catalog["stats"]["uniqueItems"], 1238)
        self.assertEqual(catalog["stats"]["modelOnlyRecords"], 61)
        self.assertEqual(catalog["stats"]["attNPCMatches"], 219)
        self.assertEqual(catalog["stats"]["attSharedNPCMatches"], 1)
        self.assertEqual(catalog["wholeInstanceContexts"]["blackrock spire.lua"]["instanceID"], 229)
        oggleflint=records["ragefire"]["ragefire:1:1"]
        self.assertEqual(list(oggleflint["itemIDs"].values()), [272996,272998,272999])
        self.assertEqual(oggleflint["creatureID"],11517)
        self.assertEqual(oggleflint["matchedBy"],"npcID")
        self.assertEqual(oggleflint["identitySourceKey"],"LibQuestDB:npc:11517")
        self.assertNotIn("sourceBossID",oggleflint)
        self.assertTrue(all(record["itemIDs"] for record in records["deadmines"].values()))
        self.assertTrue(all(record["itemIDs"] for record in records["upperblackrock"].values()))
        lady=next(row for row in records["scholomance"].values() if row["name"]=="Lady Illucia Barov")
        self.assertEqual(lady["matchedBy"],"shared-npcID")
        self.assertTrue(lady["sharedSourceKeys"])
        self.assertIn(18680,lady["itemIDs"].values())
        withermaw = records["blackmawhold"]["blackmawhold:1:1"]
        self.assertEqual(withermaw["creatureID"], 247195)
        self.assertEqual(list(withermaw["itemIDs"].values()), [280062, 280063, 280064])
        lucifron = next(r for bosses in records.values() for r in bosses.values() if r["name"] == "Lucifron")
        self.assertEqual(lucifron["creatureID"], 12118)
        self.assertTrue(lucifron["lootUnavailable"])
        self.assertEqual(lucifron["itemIDs"], {})


if __name__ == "__main__":
    unittest.main()
