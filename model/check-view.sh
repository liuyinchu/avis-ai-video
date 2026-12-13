#!/bin/bash
set -euo pipefail
chrome='/Applications/Google Chrome.app/Contents/MacOS/Google Chrome'
mkdir -p .build
cat > .build/check-view.js <<'EOF'
<script>
(function(){
const el=id=>document.getElementById(id);
const test=(v,name)=>{if(!v)throw Error(name)};
test(el("mixed").querySelectorAll("polyline").length===2,"curves");
test(Math.abs(+el("vD").innerText-74.21)<.02,"baseline");
document.querySelector('[data-pair="100,5"]').click();
test(+el("vD").innerText<+el("vS").innerText,"force");
document.querySelectorAll("#mode button")[1].click();
test(el("cross").innerText.includes("没有正的交点"),"equal frequency");
document.querySelectorAll("#mode button")[2].click();
test(el("cross").innerText.includes("0.94"),"retune");
el("reset").click();
test(el("cross").innerText.includes("2.61"),"reset");
for(const key of ["frequency","pulse"]){
 const buttons=document.querySelectorAll("#"+key+" button");
 buttons[1].click();buttons[0].click();
}
test(![...document.querySelectorAll("svg")].some(s=>/NaN|Infinity/.test(s.innerHTML)),"data");
test(document.querySelectorAll("[data-time]").length===5,"chapters");
test(document.documentElement.scrollWidth<=window.innerWidth+1,"no overflow");
document.title="AVIS_VIEW_OK";
})();
</script>
EOF
sed '/^<\/html>/d;s|src="AVIS.mp4"|src="../output/AVIS.mp4"|' output/研究导览.html > .build/inspect.html
cat .build/check-view.js >> .build/inspect.html
echo '</html>' >> .build/inspect.html
for size in 1440,970 390,844; do
  "$chrome" --headless --user-data-dir="$PWD/.build/chrome-test" --no-first-run --no-default-browser-check --disable-sync --disable-background-networking --disable-component-update --disable-extensions --window-size="$size" --screenshot="$PWD/.build/view-$size.png" --dump-dom "file://$PWD/.build/inspect.html" > .build/dom.html 2>.build/driver.log
  grep -q '<title>AVIS_VIEW_OK</title>' .build/dom.html
  echo "Passed offline explorer tests $size"
done
