#!/bin/bash
set -e
DIR="TienAnhEditor/Resources/HeavyAssets"
mkdir -p "$DIR"
if [ ! -f "$DIR/heavy_asset.bin" ]; then
  echo "Creating 150MB random asset..."
  dd if=/dev/urandom of="$DIR/heavy_asset.bin" bs=1048576 count=150
fi
ls -lh "$DIR/heavy_asset.bin"
