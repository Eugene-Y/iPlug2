#!/usr/bin/env bash
# Table of blink.sh results: per run, the grabs and how many of them were more than 20/50/90 % black.
# Usage: table.sh <evidence dir>...   (each holding blink.sh/open.sh run directories)
for root in "$@"; do
  for f in "$root"/*/frames.txt.gz; do
    awk -v run="${f%/frames.txt.gz}" '{ n++; if ($2 > m) m = $2; if ($2 > 0.2) a++; if ($2 > 0.5) b++; if ($2 > 0.9) c++ }
      END { printf "%-48s grabs %6d  >20%% %5d  >50%% %5d  >90%% %5d  max %.3f\n", run, n, a, b, c, m }' <(gzip -dc "$f")
  done
done
