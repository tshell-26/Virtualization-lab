#!/usr/bin/env bash

lvremove /dev/pve/data
lvresize -l +100% FREE /dev/pve/root
reside2fs /dev/mapper/pve-root
