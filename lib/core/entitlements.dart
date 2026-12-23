/// Features that could one day be gated. Nothing is: no billing, no Pro locks.
enum Feature { sorting, money, deliveries, rules, scheduling, backup, search, themes }

class Entitlements {
  const Entitlements._();

  static bool isEnabled(Feature f) => true;
}
