import 'package:firebase_auth/firebase_auth.dart';
import 'package:material_ui/material_ui.dart';
import 'package:permission_app/services/room_check_service.dart';
import 'room_check_controller.dart';
import 'room_check_screen.dart';

class RoomCheckPage extends StatefulWidget {
  const RoomCheckPage({super.key});
  @override
  State<RoomCheckPage> createState() => _RoomCheckPageState();
}

class _RoomCheckPageState extends State<RoomCheckPage> {
  late final RoomCheckController _controller = RoomCheckController(
    service: RoomCheckService(),
    adminId: FirebaseAuth.instance.currentUser!.uid,
    night: DateTime.now(),
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      RoomCheckScreen(controller: _controller);
}
