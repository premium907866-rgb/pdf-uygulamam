#!/bin/bash
python3 -I android_patch/gn/clean43.py || true
rm -rf android_patch/gn
exit 0
