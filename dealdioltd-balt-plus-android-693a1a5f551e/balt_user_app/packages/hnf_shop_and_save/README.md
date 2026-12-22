# `hnf_shop_and_save`

Universal, reusable **HNF Shop & Save** Flutter module for Saalai TV, Thirai, Hillingdon Rewards, Red Cherry, DD Points, Honey & Ghee, Charity Rewards, and future white labels.

> **Demo / Sandbox status:** Ships with `MockHnfRewardsRepository` backed by the extracted 334-row GBP Tillo baseline (`assets/data/tillo_catalogue_seed.json`) and illustrative local merchants, balances, and demo codes. Replace with an authenticated HTTP implementation of `HnfRewardsRepository` calling your Laravel `/api/v1` engine before production release.

## Two Integration Modes

Add the package to any host Flutter app:

```yaml
dependencies:
  hnf_shop_and_save:
    path: ../mobile/hnf_shop_and_save
```

### 1. Single "Rewards" Button (Full 4-Tab Module)

Opens automatic account connection (no extra registration) followed by `Explore | My Cards | My Rewards | Activity`:

```dart
ElevatedButton(
  onPressed: () => HnfRewardsModule.open(
    context,
    appKey: HnfAppKey.saalaiTv,
    session: HnfHostSession(
      externalCustomerId: currentUser.id,
      displayName: currentUser.name,
      maskedEmail: currentUser.maskedEmail,
      hostAccessToken: currentUser.oidcToken,
    ),
  ),
  child: const Text('Rewards'),
);
```

### 2. Embedded "Rewards" Bottom Tab (Keep Host Bottom Bar)

```dart
HnfRewardsTabView(
  appKey: HnfAppKey.saalaiTv,
  session: hostSession,
)
```

## Running the Sample Host App

Open `mobile/hnf_shop_and_save/example` in Android Studio, or run:

```bash
cd mobile/hnf_shop_and_save/example
flutter run
```
