import 'package:flutter/material.dart';

// Araclar ekranindaki her kutu buraya kaydolur; yeni duzen (gruplar) bu listeden cizilir.
class RegTool {
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;
  const RegTool(this.icon, this.label, this.color, this.onTap);
}

class ToolRegistry {
  static final Map<String, RegTool> items = {};

  static void reg(IconData icon, String label, Color color, VoidCallback onTap) {
    items[label] = RegTool(icon, label, color, onTap);
  }
}
