#
# This file is the cnn-dma-test recipe.
#

SUMMARY = "Simple cnn-dma-test application"
SECTION = "PETALINUX/apps"
LICENSE = "MIT"
LIC_FILES_CHKSUM = "file://${COMMON_LICENSE_DIR}/MIT;md5=0835ade698e0bcf8506ecda2f7b4f302"

SRC_URI = "file://cnn-dma-test.c \
	   file://Makefile \
		  "

S = "${WORKDIR}"

DEPENDS += "jpeg libraw"
RDEPENDS:${PN} += "ffmpeg"

do_compile() {
	     oe_runmake
}

do_install() {
	     install -d ${D}${bindir}
	     install -m 0755 cnn-dma-test ${D}${bindir}
}