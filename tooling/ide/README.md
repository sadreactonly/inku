# Inku editor integrations

## VS Code

On an Apple Silicon Mac, download `ink-ui-wizard-vscode.vsix` from the
[Inku releases](https://github.com/sadreactonly/inku/releases). Open **Extensions**
in VS Code, choose **Install from VSIX…** from the **…** menu, and select the
downloaded file.

1. Open the Command Palette and select **Inku: New Project**.
2. Choose **Download Inku SDK** when prompted. If you already have the SDK,
   choose **Select Local SDK** and select the folder containing `bin/inku`.
3. Enter a project name and choose a parent folder. VS Code opens the new project.
4. Trust the new workspace and press **F5**, or select **Inku: Run Simulator**.
   The simulator starts the app and restarts it when you save Dart changes.

The **Inku** output channel shows CLI and simulator messages. To change the SDK
used by the extension, run **Inku: Select Local SDK**.

## Android Studio

Download and extract the SDK from the
[Inku releases](https://github.com/sadreactonly/inku/releases), then download
`ink-ui-wizard-android-studio.zip`. In Android Studio, open **Settings** →
**Plugins** → the gear menu → **Install Plugin from Disk…**, select the ZIP,
and restart. The plugin targets Android Studio builds in the 261 series.

Choose **File** → **New** → **New Inku Project…**, then select the SDK folder
containing `bin/inku`, a project name and a parent folder. Open and trust the
generated project, then choose **Run Inku Simulator** from the **Run** menu.

## Package the integrations

Run `./tooling/ide/package.sh` from the SDK checkout. The VSIX and Android
Studio ZIP are written to `build/ide/`. Use `--vscode-only` to package the VSIX
without Android Studio. If Android Studio is installed outside the standard
location, set `ANDROID_STUDIO_HOME` to its app bundle's `Contents` directory.
