Future<T> runHeavy<T>(T Function() task) async {
  // Deja pasar un cuadro para que se vea el indicador de progreso antes del cálculo.
  await Future<void>.delayed(const Duration(milliseconds: 32));
  return task();
}
