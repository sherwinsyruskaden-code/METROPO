# Trains the extra seeds one after another (one training process at a time).
$py = "..\.venv\Scripts\python"
foreach ($s in 2, 3) {
  & $py -m metropo.train --config ..\configs\training\ppo_default.json --seed $s --out "..\experiments\phase6-ppo\run4_seed$s" *> "..\experiments\phase6-ppo\run4_seed$s.log"
}
