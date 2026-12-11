import Testing
@testable import Kutu

@Test(arguments: [
    "/System/Library/CoreServices/corespeechd",
    "/usr/libexec/listener",
    "/usr/sbin/listener",
    "/System/Library/Example.app/Contents/MacOS/Example",
    "/Applications/Example.app/Contents/MacOS/Example",
    "/opt/homebrew/bin/claude",
    "/usr/bin/sox"
])
func inactiveInputDeviceDoesNotCount(path: String) {
    #expect(!PrivacyWatch.countsAsMicrophoneUse(executablePath: path, hasRunningInputDevice: false))
}

@Test func runningInputDeviceStillExcludesUnbundledSystemProcesses() {
    for path in ["/System/Library/CoreServices/corespeechd", "/usr/libexec/listener", "/usr/sbin/listener"] {
        #expect(!PrivacyWatch.countsAsMicrophoneUse(executablePath: path, hasRunningInputDevice: true))
    }
    for path in ["/System/Library/Example.app/Contents/MacOS/Example", "/opt/homebrew/bin/claude", "/usr/bin/sox"] {
        #expect(PrivacyWatch.countsAsMicrophoneUse(executablePath: path, hasRunningInputDevice: true))
    }
}
