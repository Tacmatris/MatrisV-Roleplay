#!/usr/bin/env bash
# Baut alle Modelldateien neu.  Aufruf: build.sh ARBEITSORDNER STREAM_ORDNER
# Umgebungsvariablen: PY  = Python mit bpy, numpy, pillow   CW = Aufruf des Konverters aus tools/simsons51/cwcli
set -euo pipefail
W=$1; DST=$2; PY=${PY:-python3}; CW=${CW:?CW muss den cwcli-Aufruf enthalten}
cd "$(dirname "$0")"; mkdir -p "$W/bin" "$W/rt" "$DST"
"$PY" tex.py "$W/tex" "$W/html" & "$PY" export.py "$W" body0 & "$PY" export.py "$W" body1 &
( "$PY" export.py "$W" body2; "$PY" export.py "$W" body3; "$PY" export.py "$W" body4 ) & wait
"$PY" export.py "$W" mods:exh_a,exh_b,exh_c,rear_a,mir_a & "$PY" export.py "$W" mods:seat_a,seat_b,ff_a,ff_b,cov_b &
"$PY" export.py "$W" mods:rear_b,bar_a,lamp_a,lamp_b,mir_b & "$PY" export.py "$W" mods:cyl_a,cyl_b,air_a,cov_a,bar_c & wait
"$PY" export.py "$W" assemble "$W/tex"
ls "$W"/*.yft.xml | xargs -P4 -I{} sh -c "$CW"' xml2yft {} '"$W"'/bin/$(basename {} .xml) '"$W"'/tex >/dev/null'
$CW xml2ytd "$W/simsons51.ytd.xml" "$W/bin/simsons51.ytd" "$W/tex" >/dev/null
ls "$W"/bin/*.yft | xargs -P4 -I{} sh -c "$CW"' yft2xml {} '"$W"'/rt/$(basename {}).xml '"$W"'/rt/t'
$CW ytd2xml "$W/bin/simsons51.ytd" "$W/rt/simsons51.ytd.xml" "$W/rt/tex"
"$PY" verify.py "$W/rt"
mkdir -p "$DST/../html"; cp "$W/html/dials.png" "$DST/../html/"
cp "$W"/bin/*.yft "$W"/bin/*.ytd "$DST/"
