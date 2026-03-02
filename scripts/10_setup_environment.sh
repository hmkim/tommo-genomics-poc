#!/usr/bin/env bash
set -euo pipefail

echo "=== Layer 2: Environment Setup ==="

# Check if Python 3.11 is already available
if command -v python3.11 &>/dev/null; then
    echo "Python 3.11 already installed: $(python3.11 --version)"
else
    echo "Installing Python 3.11..."
    sudo dnf install -y python3.11 python3.11-pip
fi

echo ""
echo "Installing PyIceberg with S3 Tables support..."
python3.11 -m pip install --user "pyiceberg[s3fs,pyarrow]>=0.7.0"

echo ""
echo "=== Verifying imports ==="
python3.11 -c "
import pyiceberg; print(f'pyiceberg: {pyiceberg.__version__}')
import pyarrow; print(f'pyarrow:   {pyarrow.__version__}')
import boto3;   print(f'boto3:     {boto3.__version__}')
print('All imports OK')
"

echo ""
echo "=== Environment setup complete ==="
