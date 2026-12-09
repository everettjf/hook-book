# Frameworks and mechanisms {#frameworks}

The listed implementations have different dispatch and deployment surfaces. The map covers the cited snapshot or interface.

| Project or interface | Mechanism covered here | Deployment boundary | Primary evidence |
| --- | --- | --- | --- |
| Microsoft Detours | [Windows native entry detour](techniques/windows-entry-detour.md) | Instrumentation in the target process | [WIN-DETOURS](references.md#win-detours) |
| Apple Objective-C runtime | [Implementation replacement](techniques/macos-objc-imp.md) | Public runtime API in the same process | [APPLE-OBJC](references.md#apple-objc) |
| fishhook | [Mach-O import-slot rebinding](techniques/ios-imported-binding.md) | Library used inside the selected process | [IOS-FISHHOOK](references.md#ios-fishhook) |
| Android Studio ART Tooling | [Managed method instrumentation](techniques/android-art-method.md) through method-body transformation | JVMTI agent in a debuggable app | [ART-STUDIO](references.md#art-studio) |

Substrate and other jailbreak-specific implementations, Zygisk as a deployment environment, and dynamic binary instrumentation frameworks remain candidates for versioned mapping. Keep an implementation's mechanism separate from how it enters the process.
