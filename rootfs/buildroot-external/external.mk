# Nocturne OS external tree. Packages are selected in the defconfig only, so
# this file intentionally defines no extra packages.
include $(sort $(wildcard $(BR2_EXTERNAL_NOCTURNE_PATH)/package/*/*.mk))
