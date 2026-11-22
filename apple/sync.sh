#!/bin/bash
# Pack apple/ (no build output) for the device.
cd /home/claude/habit-arena && rm -f /mnt/user-data/outputs/apple-sync.tgz && tar czf /mnt/user-data/outputs/apple-sync.tgz --exclude='apple/build-output' --exclude='.build' --exclude='.swiftpm' --exclude='*.xcodeproj' --exclude='__pycache__' apple && ls -la /mnt/user-data/outputs/apple-sync.tgz
