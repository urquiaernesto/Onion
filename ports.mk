# The Fork's side of the build: everything the Rust needs that the root
# Makefile, which is Upstream's, does not have. The root Makefile includes
# this file and asks toolchain.sh for the image; those are the Fork's only
# two lines there. Porting a program then costs it one line: its
# `cd src/<program> && make` goes, and the program gets a line in the install
# table below.

# The rules below come before the root Makefile's own, and its first rule
# has to stay the default.
.DEFAULT_GOAL := all

###########################################################
# The Cargo workspace

CARGO_TARGET := armv7-unknown-linux-gnueabihf
PORTS_OUT ?= $(ROOT_DIR)/target/$(CARGO_TARGET)/release
PARITY ?= $(ROOT_DIR)/tools/parity.sh

# The install table. One line per Port: the binary, then every folder it is
# installed in, separated by `|`. The folders are the ones the C was built
# into: $(BIN_DIR) for the system's bin, a package's folder under
# $(PACKAGES_APP_DEST), $(INSTALLER_DIR)/bin for the installer. The copies
# the root Makefile makes from $(BIN_DIR) afterwards stay there.
define PORTS_TABLE
tree|$(BIN_DIR)
pressMenu2Kill|$(BIN_DIR)
setState|$(BIN_DIR)
pippi|$(BIN_DIR)
read_uuid|$(BIN_DIR)
sendkeys|$(BIN_DIR)
sendUDP|$(BIN_DIR)
detectKey|$(BIN_DIR)
cpuclock|$(BIN_DIR)
axp|$(BIN_DIR)
endef
export PORTS_TABLE

# One profile for the device. `make dev` only turns on debug logging, the
# C's LOG_DEBUG; `make asan` is for the C that remains. The tools in tools/
# run on the development machine and stay out of the device's build.
CARGO_BUILD := cargo build --release --locked --target $(CARGO_TARGET) --workspace --exclude frames
ifeq ($(DEBUG)$(SANITIZE),1)
CARGO_BUILD += --features onion-system/log-debug
endif

.PHONY: ports ports-build ports-clean parity

# The Ports are in place before the root Makefile builds the C and copies
# binaries around.
core apps: ports

ports-build:
	@$(ECHO) $(PRINT_RECIPE)
	@ONION_VERSION=$(VERSION) $(CARGO_BUILD)

ports: ports-build
	@echo "$$PORTS_TABLE" | while IFS='|' read -r binary folders; do \
		echo "$$folders" | tr '|' '\n' | while IFS= read -r folder; do \
			mkdir -p "$$folder" && cp "$(PORTS_OUT)/$$binary" "$$folder/" || exit 1; \
		done || exit 1; \
	done

deepclean: ports-clean
ports-clean:
	@rm -rf $(ROOT_DIR)/target

###########################################################
# Parity

# Every Parity check the development machine can run: the ARM binaries under
# qemu against their Reference captures. The same command locally and in
# `ci`. Outside the derived toolchain image it runs itself inside it.
ifdef ONION_TOOLCHAIN
parity: ports-build
	@$(PARITY) check
else
parity:
	@$(ROOT_DIR)/.github/scripts/in-toolchain.sh make parity
endif

###########################################################
# The derived toolchain image

# The image is named after what it is made from, and `ci` computes the same
# name with the same script.
TOOLCHAIN = $(shell $(ROOT_DIR)/.github/scripts/toolchain.sh ref)

# `make toolchain` and `make with-toolchain` get the image through the root
# Makefile's $(CACHE)/.docker, which asks toolchain.sh for it: the image the
# machine has, else the one the registry has, else a build. The marker that
# rule leaves is never believed: the image may have been removed since, or
# its sources changed, and only toolchain.sh knows which image is the one.
.PHONY: $(CACHE)/.docker
