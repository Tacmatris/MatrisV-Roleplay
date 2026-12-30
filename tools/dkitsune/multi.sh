# multi.sh out pkl tex extra -- name:view:opts ...
cd "${ARBEIT:?Arbeitsordner angeben}"; out=$1; pkl=$2; tex=$3; shift 3; n=0; L=()
for a in "$@"; do IFS='@' read -r nm v o o2 o3 <<<"$a"; L+=("$nm"); (timeout 110 python3 scripts/render.py $pkl $PWD/$tex $PWD/view/m_$nm.png $v 960x640 wheels=${WH:-src/wheels.pkl} t=1 s=6 emit=.6 amb=1.6 $o $o2 $o3 >view/m_$nm.log 2>&1 || tail -3 view/m_$nm.log) & n=$((n+1)); [ $((n%4)) = 0 ] && wait; done; wait
python3 -I - $out "${L[@]}" <<'P'
import sys
from PIL import Image
o,*n=sys.argv[1:];W=Image.new('RGB',(1920,640*((len(n)+1)//2)))
for i,k in enumerate(n): W.paste(Image.open(f'view/m_{k}.png').convert('RGB'),(i%2*960,i//2*640))
W.save(o)
P
