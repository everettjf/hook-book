# Compare interception points {#compare}

| Technique | State that can change | Path outside that surface | Evidence in this edition |
| --- | --- | --- | --- |
| [Windows entry detour](techniques/windows-entry-detour.md) | Loaded entry instructions | Inlined code | Primary sources |
| [macOS Objective-C IMP replacement](techniques/macos-objc-imp.md) | A method implementation pointer | A previously captured IMP | Local runtime replacement |
| [iOS import rebinding](techniques/ios-imported-binding.md) | A resolved slot in one caller image | A direct same-image call | Static import inspection and simulator baseline |
| [Android ART interception](techniques/android-art-method.md) | Runtime event state or method version | Another class definition or dispatch path | Emulator method-entry observation |

Choose the test according to the claim. Byte and pointer comparisons answer whether a surface differs from a baseline. A trace or fixture counter answers whether a particular invocation reached that surface. The experimental evidence here covers different claims on each platform.
