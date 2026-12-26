import 'package:ink_device/ink_device.dart';
import 'package:ink_ui/ink.dart';

import 'inspect.dart';

Future<void> main() => runApp(const DeviceInspector());

class DeviceInspector extends StatefulWidget {
  const DeviceInspector({super.key});

  @override
  State<DeviceInspector> createState() => _InspectorState();
}

class _InspectorState extends State<DeviceInspector> {
  Future<Map<String, String>> report = inspectDevice();

  @override
  Widget build(BuildContext context) => Scaffold(
    title: 'Device inspector',
    body: Padding(
      padding: EdgeInsets.all(64),
      child: FutureBuilder<Map<String, String>>(
        future: report,
        builder: (_, snapshot) {
          if (!snapshot.hasError && !snapshot.hasData) {
            return const Center(child: Text('Reading device information...'));
          }
          final error = snapshot.error;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (snapshot.hasError)
                Expanded(
                  child: Center(
                    child: Text(
                      error is DeviceException &&
                              error.reason == DeviceFailure.unsupported
                          ? 'Kindle hardware unavailable'
                          : 'Unable to read device information',
                    ),
                  ),
                )
              else
                for (final field in snapshot.data!.entries)
                  Expanded(
                    child: Row(
                      children: [
                        Text(field.key, fontSize: 40),
                        const Spacer(),
                        Text(field.value, fontSize: 40),
                      ],
                    ),
                  ),
              const SizedBox(height: 40),
              SizedBox(
                height: 120,
                child: Button(
                  filled: true,
                  onPressed: () => setState(() => report = inspectDevice()),
                  child: Text(snapshot.hasError ? 'Retry' : 'Refresh'),
                ),
              ),
            ],
          );
        },
      ),
    ),
  );
}
