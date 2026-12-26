#!/bin/sh
set -eu
cd "$(dirname "$0")/../.."
case ${1:-} in
    "") android=true ;;
    --vscode-only) android=false ;;
    *) echo "Usage: $0 [--vscode-only]" >&2; exit 2 ;;
esac
studio=${ANDROID_STUDIO_HOME:-/Applications/Android Studio.app/Contents}
jbr="$studio/jbr/Contents/Home/bin"
out="$PWD/build/ide"
mkdir -p "$out"
stage=$(mktemp -d "$out/package.XXXXXX")
trap 'rm -rf "$stage"' EXIT

if "$android"; then
    mkdir -p "$stage/classes" "$stage/ink-ui-wizard/lib"
    "$jbr/javac" -proc:none -classpath "$studio/lib/*" -d "$stage/classes" \
        tooling/ide/android-studio/src/main/java/inkui/wizard/*.java
    "$jbr/jar" --create --file "$stage/ink-ui-wizard/lib/ink-ui-wizard.jar" \
        -C tooling/ide/android-studio/src/main/resources META-INF -C "$stage/classes" .
fi
python3 - "$stage" "$out" "$android" <<'PY'
import json
from pathlib import Path
import sys
from zipfile import ZipFile, ZIP_DEFLATED

stage, out = map(Path, sys.argv[1:3])
if sys.argv[3] == "true":
    with ZipFile(out / "ink-ui-wizard-android-studio.zip", "w", ZIP_DEFLATED) as archive:
        jar = stage / "ink-ui-wizard/lib/ink-ui-wizard.jar"
        archive.write(jar, jar.relative_to(stage))

source = Path("tooling/ide/vscode")
package = json.loads((source / "package.json").read_text())
manifest = f"""\
<PackageManifest Version="2.0.0" xmlns="http://schemas.microsoft.com/developer/vsx-schema/2011">
  <Metadata>
    <Identity Id="{package['name']}" Version="{package['version']}" Publisher="{package['publisher']}" Language="en-US"/>
    <DisplayName>{package['displayName']}</DisplayName>
    <Description>{package['description']}</Description>
    <Properties>
      <Property Id="Microsoft.VisualStudio.Code.Engine" Value="{package['engines']['vscode']}"/>
    </Properties>
  </Metadata>
  <Installation><InstallationTarget Id="Microsoft.VisualStudio.Code"/></Installation>
  <Dependencies/>
  <Assets>
    <Asset Type="Microsoft.VisualStudio.Code.Manifest" Path="extension/package.json" Addressable="true"/>
  </Assets>
</PackageManifest>
"""
content_types = """\
<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">
  <Default Extension="vsixmanifest" ContentType="text/xml"/>
  <Default Extension="json" ContentType="application/json"/>
  <Default Extension="js" ContentType="application/javascript"/>
</Types>
"""
with ZipFile(out / "ink-ui-wizard-vscode.vsix", "w", ZIP_DEFLATED) as archive:
    archive.writestr("extension.vsixmanifest", manifest)
    archive.writestr("[Content_Types].xml", content_types)
    for name in ("package.json", "extension.js"):
        archive.write(source / name, f"extension/{name}")
PY
printf '%s\n' "$out/ink-ui-wizard-vscode.vsix"
if "$android"; then
    printf '%s\n' "$out/ink-ui-wizard-android-studio.zip"
fi
