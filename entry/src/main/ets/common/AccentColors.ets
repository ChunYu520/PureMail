export class AccentColors {
  static tint(color: string, alpha: string): string {
    return '#' + alpha + color.slice(-6);
  }

  static foreground(color: string): Color {
    const rgb = parseInt(color.slice(-6), 16);
    const luminance = 0.2126 * AccentColors.linear((rgb >> 16) & 255) +
      0.7152 * AccentColors.linear((rgb >> 8) & 255) + 0.0722 * AccentColors.linear(rgb & 255);
    return luminance > 0.179 ? Color.Black : Color.White;
  }

  private static linear(channel: number): number {
    const value = channel / 255;
    return value <= 0.04045 ? value / 12.92 : Math.pow((value + 0.055) / 1.055, 2.4);
  }
}
