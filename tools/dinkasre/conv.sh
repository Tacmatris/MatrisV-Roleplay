# conv.sh [Muster]  XML -> Binaer -> zurueckgelesen
cd "$(dirname "$0")"; export CW="dotnet $PWD/../cwcli/bin/Release/net8.0/cwcli.dll" T=$PWD/tex2/dds
[ -z "$1" ] && $CW xml2ytd out/xml/dinkasre.ytd.xml out/bin/dinkasre.ytd $T | tail -1
ls out/xml/${1:-*}.yft.xml | xargs -P4 -I{} sh -c 'n=$(basename {} .yft.xml); $CW xml2yft {} out/bin/$n.yft $T >/dev/null 2>out/rt/$n.err || echo FEHLER $n; mkdir -p out/rt/t/$n; $CW yft2xml out/bin/$n.yft out/rt/$n.yft.xml out/rt/t/$n >/dev/null 2>>out/rt/$n.err || echo RFEHLER $n'
find out/rt -name '*.err' -size +0 | head
