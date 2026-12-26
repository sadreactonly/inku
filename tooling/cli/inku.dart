import 'dart:convert';
import 'dart:io';

final sdk = File.fromUri(Platform.script).parent.parent.parent.path;
final ui = '$sdk/packages/ink_ui';
final bridge = '$sdk/runtime/libink.dylib';
final simulator =
    '$sdk/runtime/Ink UI Simulator.app/Contents/MacOS/InkSimulator';
final bundled = Directory('$sdk/dart-sdk').existsSync();
final validName = RegExp(r'^[a-z][a-z0-9_]{0,39}$');
const help = '''
Inku • Dart apps for E Ink

  inku doctor                 Check the Mac simulator setup
  inku devices                List simulator and configured InkLab targets
  inku create <directory>     Create an app and resolve packages
  inku run [-d simulator]     Open the app in the Mac simulator
  inku run --example <name>   Open an SDK example, e.g. gallery
  inku run -d inklab          Install and launch in a running InkLab guest
  inku build [kindle]         Build a Kindle ZIP
  inku install                Install into InkLab without opening the app
  inku upgrade                Update a Homebrew installation''';

Never fail(String reason) {
  stderr.writeln('inku: $reason');
  exit(1);
}

Future<void> run(
  String command,
  List<String> args, {
  String? cwd,
  Map<String, String>? env,
}) async {
  final child = await Process.start(
    command,
    args,
    workingDirectory: cwd,
    environment: env,
    mode: ProcessStartMode.inheritStdio,
  );
  final signal = ProcessSignal.sigterm.watch().listen((_) => child.kill());
  final status = await child.exitCode;
  await signal.cancel();
  if (status != 0) exit(status < 0 ? 128 - status : status);
}

Future<void> resolve(String path) async {
  final config = File('$path/.dart_tool/package_config.json');
  if (!config.existsSync() ||
      File(
        '$path/pubspec.yaml',
      ).lastModifiedSync().isAfter(config.lastModifiedSync())) {
    await run(Platform.resolvedExecutable, ['pub', 'get'], cwd: path);
  }
}

Future<void> create(String path) async {
  final project = Directory(path).absolute;
  final name = project.uri.pathSegments.reversed.firstWhere(
    (s) => s.isNotEmpty,
    orElse: () => '',
  );
  if (!validName.hasMatch(name) || name == 'ink_ui') {
    fail(
      'Use up to 40 lowercase letters, digits and underscores starting with a letter. ink_ui is reserved.',
    );
  }
  if (FileSystemEntity.typeSync(project.path, followLinks: false) !=
      FileSystemEntityType.notFound) {
    fail('Project path already exists: $path');
  }
  project.createSync(recursive: true);
  void write(String file, String content) {
    File('${project.path}/$file')
      ..createSync(recursive: true)
      ..writeAsStringSync(content);
  }

  void json(String file, Object data) =>
      write(file, '${const JsonEncoder.withIndent("  ").convert(data)}\n');
  final title = name
      .split('_')
      .where((s) => s.isNotEmpty)
      .map((s) => s[0].toUpperCase() + s.substring(1))
      .join(' ');
  json('ink.json', {'name': name});
  write('pubspec.yaml', '''name: $name
version: 0.1.0
publish_to: none
environment:
  sdk: ^3.9.0
dependencies:
  ink_ui:
    path: ${jsonEncode(ui)}
''');
  write(
    'bin/main.dart',
    File(
      '$ui/example/counter.dart',
    ).readAsStringSync().replaceAll('Ink Widgets', title),
  );
  write('.gitignore', '/.dart_tool/\n/build/\n/.idea/\n');
  final skills = Directory('$sdk/tooling/skills/ink');
  for (final item
      in skills
          .listSync(recursive: true, followLinks: false)
          .whereType<File>()) {
    write(
      '.agents/skills/ink${item.path.substring(skills.path.length)}',
      item.readAsStringSync(),
    );
  }
  final quoted = sdk.replaceAll("'", "'\\''");
  write('ink', '''#!/bin/sh
set -eu
cd "\$(dirname "\$0")"
exec '$quoted/ink' "\$@"
''');
  await run('/bin/chmod', ['755', '${project.path}/ink']);
  const label = 'Run Inku Simulator';
  if (bundled) json('.vscode/settings.json', {'dart.sdkPath': '$sdk/dart-sdk'});
  json('.vscode/tasks.json', {
    'version': '2.0.0',
    'tasks': [
      {
        'label': label,
        'type': 'process',
        'command': '/bin/sh',
        'args': [r'${workspaceFolder}/ink', 'run', '-d', 'simulator'],
        'problemMatcher': <String>[],
        'runOptions': {'instanceLimit': 1},
      },
    ],
  });
  String template(String file) =>
      File('$sdk/tooling/cli/templates/$file').readAsStringSync();
  write('.run/$label.run.xml', template('simulator.run.xml'));
  write('README.md', template('README.md').replaceAll('{title}', title));
  stdout.writeln('Created ${project.path}');
  await resolve(project.path);
  stdout.writeln(
    'Open the folder and press F5 with the Inku extension, or run inku run from the project.',
  );
}

bool usable(String command, List<String> args) {
  try {
    return Process.runSync(command, args).exitCode == 0;
  } on ProcessException {
    return false;
  }
}

void doctor() {
  void check(bool ready, String label, String remedy) {
    stdout.writeln(ready ? '[✓] $label' : '[!] $label — $remedy');
    if (!ready) exitCode = 1;
  }

  check(Platform.isMacOS, 'macOS', 'The desktop simulator requires macOS.');
  final version = Platform.version.split('.').take(2).map(int.parse).toList();
  check(
    version.first == 3 && version.last >= 9,
    'Dart ${Platform.version.split(" ").first}',
    'Install Dart 3.9 or newer within Dart 3.',
  );
  check(
    File('$ui/lib/ink.dart').existsSync() &&
        File('$ui/native/assets/Roboto-Regular.ttf').existsSync(),
    'Inku framework and font',
    'Reinstall the SDK.',
  );
  if (bundled) {
    check(
      File(simulator).existsSync() && File(bridge).existsSync(),
      'Prebuilt simulator',
      'Reinstall the Apple Silicon SDK.',
    );
  } else {
    check(
      usable('swiftc', ['--version']) && usable('clang', ['--version']),
      'Apple compiler tools',
      'Install Xcode Command Line Tools.',
    );
    check(
      usable('pkg-config', ['--exists', 'freetype2']),
      'FreeType',
      'Run brew install freetype pkg-config.',
    );
  }
  if (exitCode == 0) stdout.writeln('Ready for local development.');
}

Future<void> launch(String project, String entry) async {
  if (!Platform.isMacOS) fail('The simulator requires macOS.');
  if (!File(entry).existsSync()) fail('No such entry point: $entry');
  await resolve(project);
  final env = {
    'INK_PROJECT': project,
    'INK_FONT': '$ui/native/assets/Roboto-Regular.ttf',
  };
  if (bundled) {
    await run(
      simulator,
      [Platform.resolvedExecutable, entry, bridge],
      cwd: sdk,
      env: env,
    );
  } else {
    await run('sh', ['$sdk/simulate.sh', entry], env: env);
  }
}

Future<void> dispatch(List<String> args) async {
  final project = Directory.current.path;
  switch (args) {
    case [] || ['--help'] || ['-h'] || ['help']:
      print(help);
    case ['doctor']:
      doctor();
    case ['devices']:
      if (Platform.isMacOS) print('simulator • macOS');
      final backend = File(
        '${Platform.environment["INKLAB_ROOT"] ?? "$sdk/../inklab"}/local/backend',
      );
      if (backend.existsSync()) {
        final machines = Directory(
          '${backend.readAsStringSync().trim()}/machines',
        );
        if (machines.existsSync()) {
          for (final dir in machines.listSync().whereType<Directory>()) {
            final name = dir.uri.pathSegments.reversed.skip(1).first;
            if (FileSystemEntity.typeSync('${dir.path}/$name.serial.sock') ==
                FileSystemEntityType.unixDomainSock)
              print('inklab • $name');
          }
        }
      }
    case ['create', final directory]:
      await create(directory);
    case ['run', '--example', final name]:
      if (!validName.hasMatch(name))
        fail('Use an example name such as counter or gallery.');
      await launch(bundled ? ui : sdk, '$ui/example/$name.dart');
    case ['upgrade']:
      if (!bundled || !sdk.endsWith('/share/inku'))
        fail(
          'For a manual install, replace the SDK at the same path with the latest release from https://github.com/sadreactonly/inku/releases/latest',
        );
      await run('brew', ['upgrade', '--cask', 'inku']);
    case ['run'] ||
        ['run', '-d', 'simulator'] ||
        ['run', '-d', 'inklab'] ||
        ['install'] ||
        ['build'] ||
        ['build', 'kindle']:
      final config = File('ink.json');
      if (!config.existsSync() || !File('bin/main.dart').existsSync())
        fail('Open an Inku project with ink.json and bin/main.dart first.');
      final data = jsonDecode(config.readAsStringSync());
      if (data is! Map ||
          data['name'] is! String ||
          !validName.hasMatch(data['name']))
        fail('Invalid project name in ink.json.');
      final name = data['name'] as String;
      if (args.first == 'build') {
        await run('sh', ['$sdk/build.sh', 'project', project, name]);
      } else if (args.first == 'install' || args.last == 'inklab') {
        await run('sh', [
          '$sdk/tooling/emulator/run-counter.sh',
          '--inklab',
          '--project',
          project,
          name,
          if (args.first == 'install') '--install-only',
        ]);
      } else {
        await launch(project, '$project/bin/main.dart');
      }
    default:
      fail('Invalid command or options.\n$help');
  }
}

Future<void> main(List<String> args) async {
  try {
    await dispatch(args);
  } on IOException catch (e) {
    fail(e.toString());
  } on FormatException catch (e) {
    fail(e.message);
  }
}
