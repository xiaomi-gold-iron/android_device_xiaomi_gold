#
# SPDX-FileCopyrightText: The LineageOS Project
# SPDX-License-Identifier: Apache-2.0
#

LOCAL_PATH := $(call my-dir)

ifeq ($(TARGET_DEVICE),gold)

$(call add-radio-file-sha1-checked,radio/lk.img,b247ac94785baee5314118d357384cabbe638c00)

endif
