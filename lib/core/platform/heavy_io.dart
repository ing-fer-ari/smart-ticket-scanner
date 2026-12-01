import 'dart:isolate';

Future<T> runHeavy<T>(T Function() task) => Isolate.run(task);
