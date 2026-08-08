#
# Copyright (C) 2026 The Android Open Source Project
# Copyright (C) 2026 SebaUbuntu's TWRP device tree generator
#
# SPDX-License-Identifier: Apache-2.0
#

PRODUCT_MAKEFILES := \
    $(LOCAL_DIR)/twrp_pearl.mk \
    $(LOCAL_DIR)/omni_pearl.mk

COMMON_LUNCH_CHOICES := \
    twrp_pearl-user \
    twrp_pearl-userdebug \
    twrp_pearl-eng \
    omni_pearl-user \
    omni_pearl-userdebug \
    omni_pearl-eng
