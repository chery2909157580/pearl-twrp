#
# Copyright (C) 2026 The Android Open Source Project
# Copyright (C) 2026 SebaUbuntu's TWRP device tree generator
#
# SPDX-License-Identifier: Apache-2.0
#

# twrp-12.1 AOSP manifest: lunch combos are auto-registered via AndroidProducts.mk.
# add_lunch_combo triggers a Bash 5.x pop_var_context bug on Ubuntu 22.04 runners.
export ALLOW_MISSING_DEPENDENCIES=true
