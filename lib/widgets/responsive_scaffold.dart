
import 'package:flutter/material.dart';

class ResponsiveScaffold extends StatelessWidget {
  const ResponsiveScaffold({
    super.key,
    required this.title,
    required this.selectedIndex,
    required this.destinations,
    required this.onDestinationSelected,
    required this.body,
    this.actions = const <Widget>[],
  });

  final String title;
  final int selectedIndex;
  final List<NavigationDestination> destinations;
  final ValueChanged<int> onDestinationSelected;
  final Widget body;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final screenWidth = MediaQuery.sizeOf(context).width;
    final drawerWidth = screenWidth < 400
        ? screenWidth * 0.86
        : screenWidth < 700
            ? 340.0
            : 320.0;

    return Scaffold(
      drawer: Drawer(
        width: drawerWidth,
        backgroundColor: Colors.white,
        child: SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 24, 20, 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 46,
                          height: 46,
                          decoration: BoxDecoration(
                            color: const Color(0xFF123A70),
                            borderRadius: BorderRadius.circular(13),
                          ),
                          child: const Icon(
                            Icons.construction,
                            color: Colors.white,
                            size: 27,
                          ),
                        ),
                        const SizedBox(width: 12),
                        const Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'CONSTRUCTION',
                                style: TextStyle(
                                  color: Color(0xFF142D4E),
                                  fontSize: 14,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 0.8,
                                ),
                              ),
                              SizedBox(height: 3),
                              Text(
                                'ESTIMATOR',
                                style: TextStyle(
                                  color: Color(0xFF2878D0),
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: 2,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 22),
                    Text(
                      title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Color(0xFF64748B),
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1, color: Color(0xFFE6ECF3)),
              const Padding(
                padding: EdgeInsets.fromLTRB(20, 20, 20, 10),
                child: Text(
                  'WORKSPACE',
                  style: TextStyle(
                    color: Color(0xFF94A3B8),
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.2,
                  ),
                ),
              ),
              Expanded(
                child: ListView.builder(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 4,
                  ),
                  itemCount: destinations.length,
                  itemBuilder: (context, index) {
                    final destination = destinations[index];
                    final isSelected = selectedIndex == index;

                    return Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: ListTile(
                        selected: isSelected,
                        selectedTileColor: const Color(0xFFEAF3FF),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(11),
                        ),
                        leading: IconTheme(
                          data: IconThemeData(
                            color: isSelected
                                ? const Color(0xFF1769C2)
                                : const Color(0xFF64748B),
                            size: 21,
                          ),
                          child: isSelected
    ? (destination.selectedIcon ?? destination.icon)
    : destination.icon,
                        ),
                        title: Text(
                          destination.label,
                          style: TextStyle(
                            color: isSelected
                                ? const Color(0xFF1557A0)
                                : const Color(0xFF334155),
                            fontSize: 14,
                            fontWeight: isSelected
                                ? FontWeight.w700
                                : FontWeight.w500,
                          ),
                        ),
                        trailing: isSelected
                            ? const Icon(
                                Icons.circle,
                                size: 8,
                                color: Color(0xFF2878D0),
                              )
                            : null,
                        onTap: () {
                          Navigator.of(context).pop();
                          onDestinationSelected(index);
                        },
                      ),
                    );
                  },
                ),
              ),
              const Divider(height: 1, color: Color(0xFFE6ECF3)),
              const Padding(
                padding: EdgeInsets.all(16),
                child: Text(
                  'Construction Estimator',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Color(0xFF94A3B8),
                    fontSize: 11,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
      appBar: AppBar(
        automaticallyImplyLeading: true,
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        elevation: 0,
        titleSpacing: 4,
        title: Text(
          title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            color: Color(0xFF142D4E),
            fontSize: 17,
            fontWeight: FontWeight.w700,
          ),
        ),
        actions: [
          ...actions,
          const SizedBox(width: 8),
        ],
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(1),
          child: Divider(
            height: 1,
            thickness: 1,
            color: Color(0xFFE6ECF3),
          ),
        ),
      ),
      body: body,
    );
  }
}
