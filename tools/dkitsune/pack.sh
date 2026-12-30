# baut Binaerdateien und liest sie zur Pruefung zurueck
cd "${ARBEIT:?Arbeitsordner angeben}"; CW="dotnet cwcli/bin/Release/net8.0/cwcli.dll"
python3 -I scripts/ytd.py out/tex out/xml/dkitsune.ytd.xml dkitsune src/car.ytd.xml
(ls out/xml/*.yft.xml | xargs -P3 -I{} sh -c "$CW"' xml2yft {} out/bin/$(basename {} .xml) out/tex' & $CW xml2ytd out/xml/dkitsune.ytd.xml out/bin/dkitsune.ytd out/tex; wait)
(ls out/bin/*.yft | xargs -P3 -I{} sh -c "$CW"' yft2xml {} out/rt/$(basename {}).xml out/rt/t' & $CW ytd2xml out/bin/dkitsune.ytd out/rt/dkitsune.ytd.xml out/rt/tex;wait)
(python3 -I scripts/cache.py scripts out/rt/dkitsune_hi.yft.xml out/rt/hi.pkl; python3 -I scripts/wheel.py scripts out/rt/dkitsune_hi.yft.xml out/rt/whi.pkl >/dev/null) &
for l in High Medium Low VeryLow; do (python3 -I scripts/cache.py scripts out/rt/dkitsune.yft.xml out/rt/$l.pkl $l;python3 -I scripts/wheel.py scripts out/rt/dkitsune.yft.xml out/rt/w$l.pkl $l>/dev/null) & done; wait; ls -l out/bin out/rt/*.pkl
