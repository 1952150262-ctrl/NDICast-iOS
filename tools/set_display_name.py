import plistlib, sys, os

root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
path = os.path.join(root, "BroadcastExtension", "Info.plist")
with open(path, "rb") as f:
    d = plistlib.load(f)
d["CFBundleDisplayName"] = "$" + "(XP_NAME)"
with open(path, "wb") as f:
    plistlib.dump(d, f, sort_keys=False)
print("CFBundleDisplayName =", d["CFBundleDisplayName"])
