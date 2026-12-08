# Jana 4S - unofficial Jańa Post client for iPhone 4/4S/5/5C, iOS 6.0 - 10.3.4.
# Same toolchain as WA4s.67 (see CLAUDE.md): SDK 9.3, armv7 + armv7s.
TARGET := iphone:clang:9.3:6.0
ARCHS = armv7 armv7s

include $(THEOS)/makefiles/common.mk

APPLICATION_NAME = Jana4S

Jana4S_FILES = $(wildcard Sources/*.m)
Jana4S_FRAMEWORKS = UIKit Foundation CoreGraphics QuartzCore Security MapKit CoreLocation CoreImage
Jana4S_CFLAGS = -fobjc-arc -ISources -Wno-deprecated-declarations -fno-objc-exceptions -fno-exceptions
Jana4S_RESOURCE_DIRS = Resources
# Keychain needs an access group in the (fake) signature, otherwise iOS 10
# refuses SecItemAdd and the login is lost when the app is closed.
Jana4S_CODESIGN_FLAGS = -Sentitlements.plist

include $(THEOS_MAKE_PATH)/application.mk
