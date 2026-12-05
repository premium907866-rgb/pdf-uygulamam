#!/bin/bash
python3 android_patch/patch_viewer.py build_proj/lib || true
python3 android_patch/patch_home.py build_proj/lib || true
