# CLAUDE.md

## Package installation requires approval

Always ask the user for explicit approval before installing anything. This covers:

- SDKs and toolchains (Flutter, Dart, Android SDK, JDK)
- System packages (`apt`, `brew`, etc.)
- Global CLI tools (`dart pub global activate`, `npm install -g`, `pip install`)
- Adding or upgrading a dependency in `pubspec.yaml` (`flutter pub add`, `dart pub add`, version bumps)
- Running `flutter pub get` / `dart pub get` / `flutter pub upgrade`

When asking, list each package with its version and a one-line reason it is needed. Wait for a clear "yes" before running the command. Approval for one package does not cover others, and approval in an earlier session does not carry over.

If approval isn't given, continue with what is already installed and say which package was not used.
