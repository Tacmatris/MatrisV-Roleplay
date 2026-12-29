#!/usr/bin/env bash
# Baut alle Modelldateien neu.  Aufruf: build.sh ARBEITSORDNER STREAM_ORDNER
# Umgebungsvariablen: PY  = Python mit bpy, numpy, pillow   CW = Aufruf des Konverters aus tools/streetking/cwcli
set -euo pipefail
W=$1; DST=$2; PY=${PY:-python3}; CW=${CW:?CW muss den cwcli-Aufruf enthalten}
cd "$(dirname "$0")"; mkdir -p "$W/bin" "$W/rt" "$DST"
"$PY" tex.py "$W/tex" "$W/html" & "$PY" export.py "$W" body0 & "$PY" export.py "$W" body1 &
( "$PY" export.py "$W" body2; "$PY" export.py "$W" body3; "$PY" export.py "$W" body4 ) & wait
"$PY" -c 'import mods; n = list(mods.MODS); [print("mods:" + ",".join(n[i::4])) for i in range(4)]' | xargs -P4 -I{} "$PY" export.py "$W" {}
"$PY" export.py "$W" assemble "$W/tex"
ls "$W"/*.yft.xml | xargs -P4 -I{} sh -c "$CW"' xml2yft {} '"$W"'/bin/$(basename {} .xml) '"$W"'/tex >/dev/null'
$CW xml2ytd "$W/streetking.ytd.xml" "$W/bin/streetking.ytd" "$W/tex" >/dev/null
ls "$W"/bin/*.yft | xargs -P4 -I{} sh -c "$CW"' yft2xml {} '"$W"'/rt/$(basename {}).xml '"$W"'/rt/t'
$CW ytd2xml "$W/bin/streetking.ytd" "$W/rt/streetking.ytd.xml" "$W/rt/tex"
"$PY" verify.py "$W/rt"
mkdir -p "$DST/../html"; cp "$W/html/dials.png" "$DST/../html/"
cp "$W"/bin/*.yft "$W"/bin/*.ytd "$DST/"
