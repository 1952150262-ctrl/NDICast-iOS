"""生成 project.yml：3 尺寸 × 2 帧率 × 4 旋转 = 24 个广播扩展 + 1 个测量扩展"""
import os

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SRCROOT = "$(SRCROOT)"

SIZES = [(416, ""), (640, "SIZE_640")]
FPS = [(60, ""), (120, "FPS_120")]
ROTS = [(0, "ROT_0"), (90, "ROT_90"), (180, "ROT_180"), (270, "ROT_270")]

LDFLAGS = """        OTHER_LDFLAGS: >-
          -ObjC -lc++
          -framework Accelerate
          -framework VideoToolbox
          -framework CoreVideo
          -framework CoreMedia
          -framework CoreAudio
          -framework AudioToolbox
          -framework CoreServices
          -framework AVFoundation
          -framework CoreImage
          -framework Security
          -framework CoreFoundation"""

targets = []
deps = []

for size, size_flag in SIZES:
    for fps, fps_flag in FPS:
        for rot, rot_flag in ROTS:
            name = f"Ext{size}x{fps}r{rot}"
            conds = " ".join([c for c in (size_flag, fps_flag, rot_flag) if c])
            targets.append(f"""  {name}:
    templates: [BroadcastExt]
    settings:
      base:
        PRODUCT_BUNDLE_IDENTIFIER: com.local.ndicast.b{size}{fps}r{rot}
        SWIFT_ACTIVE_COMPILATION_CONDITIONS: "{conds}"
        XP_NAME: "NDI {size} {fps}fps {rot}deg"
""")
            deps.append(f"      - target: {name}\n        embed: true")

deps.append("      - target: ExtMeasure\n        embed: true")

head = f"""name: NDICast
options:
  bundleIdPrefix: com.local.ndicast
  deploymentTarget:
    iOS: "15.0"
  createIntermediateGroups: true

settings:
  base:
    SWIFT_VERSION: "5.9"
    ENABLE_BITCODE: NO
    IPHONEOS_DEPLOYMENT_TARGET: "15.0"

targetTemplates:
  BroadcastExt:
    type: app-extension
    platform: iOS
    sources:
      - path: BroadcastExtension
    dependencies:
      - framework: vendor/NDI/libndi_ios.a
        embed: false
    settings:
      base:
        INFOPLIST_FILE: BroadcastExtension/Info.plist
        CODE_SIGN_ENTITLEMENTS: BroadcastExtension/BroadcastExtension.entitlements
        HEADER_SEARCH_PATHS: "{SRCROOT}/vendor/NDI/include"
        SWIFT_OBJC_BRIDGING_HEADER: BroadcastExtension/Bridging-Header.h
        LIBRARY_SEARCH_PATHS: "{SRCROOT}/vendor/NDI"
{LDFLAGS}

targets:
  NDICast:
    type: application
    platform: iOS
    sources:
      - path: NDICast
    dependencies:
"""

app = "\n".join(deps) + f"""
      - framework: vendor/NDI/libndi_ios.a
        embed: false
    settings:
      base:
        PRODUCT_BUNDLE_IDENTIFIER: com.local.ndicast
        INFOPLIST_FILE: NDICast/Info.plist
        CODE_SIGN_ENTITLEMENTS: NDICast/NDICast.entitlements
        HEADER_SEARCH_PATHS: "{SRCROOT}/vendor/NDI/include"
        SWIFT_OBJC_BRIDGING_HEADER: NDICast/Bridging-Header.h
        LIBRARY_SEARCH_PATHS: "{SRCROOT}/vendor/NDI"
{LDFLAGS}

"""

measure = """  ExtMeasure:
    templates: [BroadcastExt]
    settings:
      base:
        PRODUCT_BUNDLE_IDENTIFIER: com.local.ndicast.bmeasure
        SWIFT_ACTIVE_COMPILATION_CONDITIONS: "SIZE_FULL ROT_0"
        XP_NAME: "NDI Measure nocrop"
"""

out = head + app + "\n".join(targets) + "\n" + measure
open(os.path.join(ROOT, "project.yml"), "w", encoding="utf-8").write(out)
print("project.yml 已生成：", len(targets), "个广播扩展 + 1 个测量扩展")
