import 'package:material_ui/material_ui.dart';

import '../core/models.dart';

const accentBlue = Color(0xff78bfff);
const background = Color(0xff0c1422);

class BathroomDoor extends StatelessWidget {
  const BathroomDoor({
    required this.peer,
    required this.selected,
    required this.onTap,
    super.key,
  });
  final Peer peer;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final online = peer.online;
    return Semantics(
      button: true,
      enabled: online,
      selected: selected,
      label: '${peer.name}, ${online ? "Disponibile" : "Offline"}',
      child: ExcludeSemantics(
        child: SizedBox(
          width: 190,
          child: OutlinedButton(
            onPressed: online ? onTap : null,
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.all(12),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(4),
              ),
              side: BorderSide(
                color: selected ? accentBlue : const Color(0xff374a62),
                width: selected ? 2 : 1,
              ),
            ),
            child: Column(
              children: [
                Container(
                  height: 160,
                  decoration: BoxDecoration(
                    color: online ? const Color(0xff609fd4) : background,
                    border: Border.all(
                      color: const Color(0xff4b596b),
                      width: 6,
                    ),
                  ),
                  padding: EdgeInsets.only(right: online ? 16 : 0),
                  child: Container(
                    color: online
                        ? const Color(0xff2c4662)
                        : const Color(0xff121e2f),
                    child: const Column(
                      children: [
                        SizedBox(height: 22),
                        Center(
                          child: Text(
                            'WC',
                            style: TextStyle(color: accentBlue),
                          ),
                        ),
                        Spacer(),
                        Align(
                          alignment: Alignment.centerRight,
                          child: Icon(
                            Icons.horizontal_rule,
                            color: Color(0xff95abc5),
                          ),
                        ),
                        Spacer(),
                        Divider(color: Color(0xff58677b)),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  peer.name,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white),
                ),
                const SizedBox(height: 6),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      selected
                          ? Icons.check_circle
                          : online
                          ? Icons.circle_outlined
                          : Icons.lock_outline,
                      size: 16,
                      color: online ? accentBlue : Colors.grey,
                    ),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        online ? 'Disponibile' : 'Offline',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: online ? accentBlue : Colors.grey,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
