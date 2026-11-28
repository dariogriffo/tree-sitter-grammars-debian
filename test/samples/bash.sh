#!/bin/bash
set -e
for f in "$@"; do
  if [ -f "$f" ]; then echo "file: ${f}"; fi
done
