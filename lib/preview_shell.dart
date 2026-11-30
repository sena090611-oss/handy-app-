import 'package:material_ui/material_ui.dart';

enum PreviewView { auth, client, worker, admin }

/// Wraps the real Flutter application inside a centered 390×844 mobile frame
/// with a discrete top view switcher when running in web preview mode.
class PreviewFrameShell extends StatelessWidget {
  final PreviewView activeView;
  final ValueChanged<PreviewView> onSelectView;
  final Widget child;

  const PreviewFrameShell({
    super.key,
    required this.activeView,
    required this.onSelectView,
    required this.child,
  });

  static const double _phoneWidth = 390;
  static const double _phoneHeight = 844;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: const Color(0xFF071022),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final isCompactViewport = constraints.maxWidth <= 430;
          if (isCompactViewport) {
            return Column(
              children: [
                _switcherBar(),
                Expanded(child: child),
              ],
            );
          }

          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
                child: _switcherBar(),
              ),
              Expanded(
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 14, left: 16, right: 16),
                    child: FittedBox(
                      fit: BoxFit.contain,
                      child: Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: const Color(0xFF040914),
                          borderRadius: BorderRadius.circular(48),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.14),
                            width: 1.5,
                          ),
                          boxShadow: const [
                            BoxShadow(
                              color: Color(0xAA000000),
                              blurRadius: 48,
                              offset: Offset(0, 22),
                            ),
                          ],
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(38),
                          child: SizedBox(
                            width: _phoneWidth,
                            height: _phoneHeight,
                            child: MediaQuery(
                              data: MediaQuery.of(context).copyWith(
                                size: const Size(_phoneWidth, _phoneHeight),
                                padding: const EdgeInsets.only(top: 16, bottom: 8),
                                viewPadding: const EdgeInsets.only(top: 16, bottom: 8),
                              ),
                              child: child,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _switcherBar() {
    const items = <(PreviewView, String)>[
      (PreviewView.auth, 'Inicio / Login'),
      (PreviewView.client, 'Vista Cliente'),
      (PreviewView.worker, 'Vista Trabajador'),
      (PreviewView.admin, 'Vista Administrador'),
    ];

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: const Color(0xFF0F2147),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: Colors.white.withValues(alpha: 0.14)),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: items.map((entry) {
            final (view, label) = entry;
            final selected = activeView == view;
            return Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2),
              child: Material(
                color: selected ? const Color(0xFFFF9D00) : Colors.transparent,
                borderRadius: BorderRadius.circular(999),
                child: InkWell(
                  borderRadius: BorderRadius.circular(999),
                  onTap: () => onSelectView(view),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 8,
                    ),
                    child: Text(
                      label,
                      style: TextStyle(
                        color: selected
                            ? const Color(0xFF0F2147)
                            : Colors.white.withValues(alpha: 0.85),
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ),
            );
          }).toList(),
        ),
      ),
    );
  }
}
