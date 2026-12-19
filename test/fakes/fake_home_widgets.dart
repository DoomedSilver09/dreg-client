import 'package:dreg_client/features/home_widgets/home_widgets.dart';
import 'package:dreg_client/features/home_widgets/widget_content.dart';

class FakeHomeWidgets implements HomeWidgetSink {
  FakeHomeWidgets({this.isPlaced = true});

  bool isPlaced;
  final shown = <({WidgetContent today, WidgetContent upcoming})>[];

  @override
  Future<bool> placed() async => isPlaced;

  @override
  Future<void> show({
    required WidgetContent today,
    required WidgetContent upcoming,
  }) async => shown.add((today: today, upcoming: upcoming));

  @override
  Stream<String> launches() => const Stream.empty();
}
