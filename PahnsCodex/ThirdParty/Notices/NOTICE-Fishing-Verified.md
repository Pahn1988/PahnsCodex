# Reviewed Forever fishing ranges

`Data/FishingVerified.lua` contains numeric area/range facts reviewed against the published Forever fishing guide:

- Source: https://www.wowhead.com/forever/guide/professions/fishing/overview-leveling
- Author: Nodge; modified 2026-12-04T13:27:59-06:00; retrieved 2026-12-05.
- Page SHA-256: 8abe700bcedd5a09b6266713ebaf76e3795730646ddc77fb56a1fe1e2d07a7c4.
- Scope: six numeric requirement rows mapped to 59 exact area identities, including the named subzone exceptions and Zephras Isle.
- Only factual numbers and identities are retained; no guide text, HTML, website code or images are distributed.

`tools/fishing_verified_facts.json` preserves the reviewed numeric facts and `tools/fishing_verified_manifest.json` protects that snapshot. Run `python3 tools/import_fishing_verified.py --client-tables <csv-directory> --check` with AreaTable.csv to check both fishing files. Omit `--check` to regenerate them. The guide-only check also works without the CSV.

Source verification does not mean a new PahnsCodex live capture or a guarantee about every water body. The separately attributed OneCast observations retain their samples, explicit scope and approximation. The compact map caption now uses only complete published ranges. Observations remain separate data and do not replace a range or add a coast name to the caption. Unrelated or unknown areas do not receive invented ranges. Existing MIT source attributions remain intact.

## Riverglades

The authored Warcraft Tavern Forever fishing guide by Luxrah explicitly lists Riverglades in its 126 minimum / 225 full-catch group. Reviewed 2026-12-05 at https://www.warcrafttavern.com/forever/guides/fishing-leveling/ ; page SHA-256 `e4242644499a56432754a7ac85db0def77b7b913a7015ba96664b872345dadb8`. This adds one exact area (16591), for 60 total area records. It is a published guide range, not a PahnsCodex live capture or a threshold extrapolated from OneCast samples. Other numeric groups from that source differ from the existing Wowhead table and are not substituted. The per-area origin is retained separately from the Wowhead catalog origin. Only numeric facts and source metadata are distributed; no article text, HTML or implementation is included.
