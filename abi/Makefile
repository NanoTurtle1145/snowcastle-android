CC ?= cc
CLANG ?= clang
CFLAGS ?= -O2 -std=c11 -Wall -Wextra -Werror
GUEST_FLAGS = --target=aarch64-linux-gnu -fuse-ld=lld -nostdlib -static -ffreestanding -fno-stack-protector -Wl,-z,max-page-size=16384
CORE = src/linux_abi.c
RUNNER = src/main.c src/elf.c src/cpu.c src/guest_syscall.c $(CORE)
.PHONY: all test clean
all: build/snowabi
test: build/test build/snowabi build/hello.elf build/cprog.elf build/semantics.elf
	./build/test
	python3 tests/integration.py
build/test: $(CORE) tests/test.c include/linux_abi.h
	mkdir -p build
	$(CC) $(CFLAGS) -Iinclude $(CORE) tests/test.c -o $@
build/snowabi: $(RUNNER) include/guest.h include/linux_abi.h
	mkdir -p build
	$(CC) $(CFLAGS) -Iinclude $(RUNNER) -o $@
build/%.elf: tests/%.S
	mkdir -p build
	$(CLANG) $(GUEST_FLAGS) $< -o $@
build/cprog.elf: tests/cprog.c
	mkdir -p build
	$(CLANG) $(GUEST_FLAGS) -O2 $< -o $@
clean:
	rm -rf build

# Optional real Android NDK probe. Pass an API-specific compiler from your NDK.
NDK_CC ?= aarch64-linux-android35-clang
.PHONY: ndk-test bionic-probe ios
ndk-test: build/snowabi
	mkdir -p build
	$(NDK_CC) -nostdlib -static -fno-pie -ffreestanding -fno-stack-protector -Wl,-z,max-page-size=16384 -O2 tests/cprog.c -o build/ndk-cprog.elf
	./build/snowabi build/ndk-cprog.elf
bionic-probe: build/snowabi
	mkdir -p build
	$(NDK_CC) -static -fno-pie -Wl,-z,max-page-size=16384 tests/bionic_smoke.c -o build/bionic-smoke.elf
	./build/snowabi build/bionic-smoke.elf
# macOS with Xcode; Linux may supply an existing iPhoneOS SDK.
# The linker creates an ad-hoc signature. Execution still requires device authorization.
IOS_SDK ?=
IOS_CC ?= clang
ios:
	mkdir -p build
ifneq ($(strip $(IOS_SDK)),)
	$(IOS_CC) --target=arm64-apple-ios15.0 -isysroot "$(IOS_SDK)" -fuse-ld=lld -Wl,-adhoc_codesign $(CFLAGS) -Iinclude $(RUNNER) -o build/snowabi-ios
else
	xcrun --sdk iphoneos clang -arch arm64 -miphoneos-version-min=15.0 $(CFLAGS) -Iinclude $(RUNNER) -o build/snowabi-ios
endif
