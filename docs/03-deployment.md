# 🚀 Deployment Guide

## Overview

This comprehensive guide covers the deployment process for the DulhaHouse Order Management System (FDH) across all supported platforms. FDH supports cross-platform deployment to mobile, desktop, and web environments.

## 📋 Prerequisites

### **System Requirements**
- **Flutter SDK**: 3.8.1 or higher
- **Dart SDK**: 3.0 or higher
- **Android Studio**: Latest stable (for Android development)
- **Xcode**: 14.0+ (for iOS development, macOS only)
- **Visual Studio**: 2022+ (for Windows development)

### **Backend Dependencies**
- **Supabase Account**: Active project with PostgreSQL database
- **Domain Name**: Custom domain (recommended for production)
- **SSL Certificate**: Valid certificate for secure connections

### **Development Tools**
- **Git**: Version control system
- **GitHub Account**: For repository hosting
- **CI/CD Platform**: GitHub Actions, GitLab CI, or similar

## 🛠️ Development Setup

### **1. Environment Configuration**

Create environment configuration files:

```bash
# Create .env file for development
cp .env.example .env
```

**`.env` file structure:**
```env
# Supabase Configuration
SUPABASE_URL=https://your-project.supabase.co
SUPABASE_ANON_KEY=your-anon-key
SUPABASE_SERVICE_ROLE_KEY=your-service-role-key

# App Configuration
APP_NAME=DulhaHouse Order Management
APP_VERSION=1.0.0
APP_BUILD_NUMBER=1

# Feature Flags
ENABLE_ANALYTICS=true
ENABLE_CRASH_REPORTING=true
ENABLE_BACKGROUND_SYNC=true

# Development Settings
DEBUG_MODE=true
LOG_LEVEL=verbose
```

### **2. Supabase Setup**

Execute the database setup script:

```sql
-- In Supabase SQL Editor
\i supabase_realtime_setup.sql
```

This script will:
- Enable Row Level Security (RLS) on tables
- Create necessary indexes for performance
- Set up real-time publications
- Configure authentication policies

### **3. Dependency Installation**

Install Flutter dependencies:

```bash
# Install dependencies
flutter pub get

# Verify installation
flutter doctor

# Run static analysis
flutter analyze
```

## 📦 Build Configurations

### **Build Variants**

FDH supports multiple build configurations:

| Configuration | Debug | Release | Profile | Purpose |
|---------------|-------|---------|---------|---------|
| **Debug** | ✅ | ❌ | ❌ | Development and testing |
| **Release** | ❌ | ✅ | ❌ | Production deployment |
| **Profile** | ❌ | ❌ | ✅ | Performance profiling |

### **Platform-Specific Builds**

#### **Android Build**

```bash
# Development build
flutter build apk --debug

# Release build (AAB format)
flutter build appbundle --release

# Release build (APK format)
flutter build apk --release

# Split ABI build (smaller size)
flutter build apk --release --split-per-abi
```

**Android Signing Configuration:**
```gradle
// android/app/build.gradle
android {
    defaultConfig {
        applicationId "com.dulhahouse.fdh"
        minSdkVersion 21
        targetSdkVersion 33
        versionCode 1
        versionName "1.0.0"
    }

    signingConfigs {
        release {
            keyAlias 'fdh-key'
            keyPassword 'your-key-password'
            storeFile file('path/to/your/keystore.jks')
            storePassword 'your-store-password'
        }
    }

    buildTypes {
        release {
            signingConfig signingConfigs.release
            minifyEnabled true
            proguardFiles getDefaultProguardFile('proguard-android.txt'), 'proguard-rules.pro'
        }
    }
}
```

#### **iOS Build**

```bash
# Development build
flutter build ios --debug

# Release build
flutter build ios --release

# Archive for App Store
flutter build ios --release
# Then open Xcode and archive for submission
```

**iOS Configuration:**
```xml
<!-- ios/Runner/Info.plist -->
<key>CFBundleDisplayName</key>
<string>DulhaHouse Order Management</string>
<key>CFBundleName</key>
<string>fdh</string>
<key>CFBundleVersion</key>
<string>1.0.0</string>
<key>CFBundleShortVersionString</key>
<string>1.0.0</string>
<key>LSApplicationCategoryType</key>
<string>public.app-category.business</string>
<key>UIStatusBarStyle</key>
<string>UIStatusBarStyleDefault</string>
<key>UIViewControllerBasedStatusBarAppearance</key>
<false/>
```

#### **Desktop Builds**

**Windows:**
```bash
# Development build
flutter build windows

# Release build
flutter build windows --release

# Create MSI installer
flutter build windows --release
# Use WiX Toolset for MSI creation
```

**macOS:**
```bash
# Development build
flutter build macos

# Release build
flutter build macos --release

# Create .app bundle
flutter build macos --release
# Code sign for distribution
```

**Linux:**
```bash
# Development build
flutter build linux

# Release build
flutter build linux --release

# Create AppImage
flutter build linux --release
# Use linuxdeployqt for AppImage creation
```

#### **Web Build**

```bash
# Development build
flutter build web

# Release build (optimized)
flutter build web --release

# Deploy to hosting
flutter build web --release --web-renderer html
```

**Web Configuration:**
```yaml
# web/manifest.json
{
  "name": "DulhaHouse Order Management",
  "short_name": "FDH",
  "description": "Offline-first order management system",
  "start_url": "/",
  "display": "standalone",
  "background_color": "#ffffff",
  "theme_color": "#000000",
  "icons": [
    {
      "src": "icons/Icon-192.png",
      "sizes": "192x192",
      "type": "image/png"
    },
    {
      "src": "icons/Icon-512.png",
      "sizes": "512x512",
      "type": "image/png"
    }
  ]
}
```

## 🚀 Deployment Strategies

### **Development Deployment**

#### **Local Development**
```bash
# Run on connected device
flutter run

# Run on specific platform
flutter run -d android
flutter run -d ios
flutter run -d chrome
```

#### **Network Testing**
```bash
# Test with real backend
flutter run --dart-define=SUPABASE_URL=https://your-project.supabase.co

# Enable debugging
flutter run --debug
```

### **Staging Deployment**

#### **Firebase App Distribution (Android/iOS)**
```bash
# Build release APKs/AABs
flutter build appbundle --release
flutter build apk --release

# Upload to Firebase
firebase appdistribution:distribute android/app/build/outputs/bundle/release/app-release.aab \
  --app 1:123456789:android:abc123... \
  --groups "qa-team"
```

#### **TestFlight (iOS)**
```bash
# Archive and upload to App Store Connect
xcodebuild -workspace Runner.xcworkspace -scheme Runner archive
xcodebuild -exportArchive -archivePath Runner.xcarchive \
  -exportPath . -exportOptionsPlist exportOptions.plist
```

#### **Web Staging**
Deploy to staging environment:
```bash
# Build for staging
flutter build web --release --dart-define=ENVIRONMENT=staging

# Deploy to staging server
firebase deploy --only hosting:staging
```

### **Production Deployment**

#### **App Store Deployment**

**Google Play Store (Android):**
1. **Prepare Release:**
   ```bash
   flutter build appbundle --release
   ```

2. **Create Release in Play Console:**
   - Upload AAB file
   - Configure store listing
   - Set up testing tracks

3. **Release Process:**
   - Internal testing → Alpha → Beta → Production
   - Gradual rollout (20% → 50% → 100%)

**App Store (iOS):**
1. **Prepare Release:**
   ```bash
   flutter build ios --release
   ```

2. **Archive in Xcode:**
   - Product → Archive
   - Upload to App Store Connect

3. **TestFlight Testing:**
   - Internal testing
   - External testing
   - App Store submission

#### **Desktop Deployment**

**Microsoft Store (Windows):**
1. **Package Creation:**
   ```bash
   flutter build windows --release
   # Create MSIX package using MSIX Packaging Tool
   ```

2. **Store Submission:**
   - Create app listing in Partner Center
   - Upload MSIX package
   - Configure store metadata

**Mac App Store (macOS):**
1. **Code Signing:**
   ```bash
   flutter build macos --release
   # Sign with Developer ID certificate
   ```

2. **Package Creation:**
   ```bash
   # Create .pkg installer
   productbuild --component "build/macos/Build/Products/Release/FDH.app" /Applications \
     --sign "Developer ID Installer: Your Name" \
     "FDH-1.0.0.pkg"
   ```

**Linux Package Managers:**
```bash
# Create Debian package
flutter build linux --release
# Use dpkg or checkinstall for .deb creation

# Create RPM package
# Use rpmbuild for .rpm creation

# Create Snap package
# Use snapcraft for .snap creation
```

#### **Web Deployment**

**Firebase Hosting:**
```bash
# Build optimized for production
flutter build web --release --web-renderer html

# Deploy to Firebase
firebase deploy --only hosting
```

**Netlify Deployment:**
```bash
# Build for production
flutter build web --release

# Deploy to Netlify
netlify deploy --prod --dir=build/web
```

**Vercel Deployment:**
```bash
# Build for production
flutter build web --release

# Deploy to Vercel
vercel --prod
```

## 🔧 Configuration Management

### **Environment Variables**

**Development:**
```env
# .env.development
SUPABASE_URL=https://dev-project.supabase.co
SUPABASE_ANON_KEY=dev-anon-key
LOG_LEVEL=verbose
```

**Staging:**
```env
# .env.staging
SUPABASE_URL=https://staging-project.supabase.co
SUPABASE_ANON_KEY=staging-anon-key
LOG_LEVEL=info
```

**Production:**
```env
# .env.production
SUPABASE_URL=https://prod-project.supabase.co
SUPABASE_ANON_KEY=prod-anon-key
LOG_LEVEL=warning
```

### **Build-Time Configuration**

```dart
// lib/core/config/app_config.dart
class AppConfig {
  static const String environment = String.fromEnvironment('ENVIRONMENT', defaultValue: 'development');
  static const String supabaseUrl = String.fromEnvironment('SUPABASE_URL');
  static const String supabaseAnonKey = String.fromEnvironment('SUPABASE_ANON_KEY');

  static bool get isProduction => environment == 'production';
  static bool get isStaging => environment == 'staging';
  static bool get isDevelopment => environment == 'development';
}
```

## 🔍 Monitoring and Analytics

### **Performance Monitoring**

**Firebase Performance:**
```dart
// Initialize Firebase Performance
await FirebasePerformance.instance.setPerformanceCollectionEnabled(true);

// Monitor custom traces
final trace = FirebasePerformance.instance.newTrace('order_sync');
await trace.start();
// ... perform operation ...
await trace.stop();
```

**Custom Analytics:**
```dart
// Track user actions
AnalyticsService.logEvent('order_created', {
  'order_id': order.id,
  'total_items': order.items.length,
  'total_amount': order.total,
});
```

### **Error Tracking**

**Sentry Integration:**
```dart
// Initialize Sentry
await SentryFlutter.init(
  (options) {
    options.dsn = 'YOUR_SENTRY_DSN';
    options.environment = AppConfig.environment;
    options.tracesSampleRate = 1.0;
  },
);

// Report errors
Sentry.captureException(exception, stackTrace: stackTrace);
```

### **Crash Reporting**

**Firebase Crashlytics:**
```dart
// Initialize Crashlytics
await FirebaseCrashlytics.instance.setCrashlyticsCollectionEnabled(true);

// Report caught exceptions
FirebaseCrashlytics.instance.recordError(error, stackTrace);
```

## 🔒 Security Considerations

### **Certificate Management**

**Android Signing:**
- Use different keystores for debug and release
- Store release keystore securely (not in version control)
- Use strong passwords and backup securely

**iOS Code Signing:**
- Use valid Apple Developer certificates
- Configure proper provisioning profiles
- Enable app transport security

**Web SSL:**
- Use valid SSL certificates for production
- Configure security headers
- Enable HTTPS enforcement

### **API Key Security**

**Environment Variables:**
```bash
# Secure storage of sensitive keys
export SUPABASE_ANON_KEY="your-secure-key"
export SENTRY_DSN="your-sentry-dsn"
```

**Runtime Security:**
```dart
// Validate API keys at runtime
class SecurityValidator {
  static bool validateSupabaseKey(String key) {
    // Implement key validation logic
    return key.isNotEmpty && key.length > 32;
  }
}
```

## 📊 Deployment Checklist

### **Pre-Deployment**
- [ ] All tests passing
- [ ] Code review completed
- [ ] Static analysis clean
- [ ] Dependencies updated
- [ ] Environment configured
- [ ] Database migrations applied

### **Deployment**
- [ ] Build artifacts created
- [ ] Signing certificates valid
- [ ] App store listings prepared
- [ ] Monitoring configured
- [ ] Rollback plan documented

### **Post-Deployment**
- [ ] Application accessible
- [ ] Real-time sync working
- [ ] Background sync functional
- [ ] Error monitoring active
- [ ] Performance metrics collecting
- [ ] User feedback channels open

## 🚨 Troubleshooting

### **Common Deployment Issues**

**Build Failures:**
```bash
# Clean and rebuild
flutter clean
flutter pub get
flutter build apk --release
```

**Network Issues:**
```bash
# Check connectivity
flutter run --device-id=YOUR_DEVICE_ID

# Verify Supabase configuration
curl -I https://your-project.supabase.co
```

**Performance Issues:**
```bash
# Profile performance
flutter run --profile

# Analyze memory usage
flutter run --debug --dart-define=ENABLE_PERFORMANCE_MONITORING=true
```

### **Platform-Specific Issues**

**Android:**
- Check USB debugging enabled
- Verify Android SDK licenses accepted
- Ensure device not in airplane mode

**iOS:**
- Trust developer certificate on device
- Check provisioning profile validity
- Verify bundle identifier matches

**Web:**
- Check browser compatibility
- Verify HTTPS certificate validity
- Test service worker functionality

## 📈 Scaling and Optimization

### **Performance Optimization**

**Bundle Size Optimization:**
```bash
# Analyze bundle size
flutter build web --analyze-size

# Split code for web
flutter build web --release --dart-define=ENABLE_CODE_SPLITTING=true
```

**Asset Optimization:**
```bash
# Compress images
flutter build apk --release --shrink

# Optimize fonts
# Use font subsetting in pubspec.yaml
```

### **CDN Integration**

**Web Asset Delivery:**
```yaml
# web/index.html
<script>
  // Load assets from CDN
  const script = document.createElement('script');
  script.src = 'https://cdn.example.com/fdh-assets.js';
  document.head.appendChild(script);
</script>
```

### **Multi-Region Deployment**

**Global Distribution:**
- Deploy to multiple Supabase regions
- Use CDN for static assets
- Configure geo-routing for optimal performance

## 🔄 Continuous Integration

### **GitHub Actions Workflow**

```yaml
# .github/workflows/deploy.yml
name: Deploy to Production

on:
  push:
    branches: [ main ]

jobs:
  build-and-deploy:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v3

      - name: Setup Flutter
        uses: subosito/flutter-action@v2
        with:
          flutter-version: '3.8.1'

      - name: Install dependencies
        run: flutter pub get

      - name: Run tests
        run: flutter test

      - name: Build web
        run: flutter build web --release

      - name: Deploy to Firebase
        uses: FirebaseExtended/action-hosting-deploy@v0
        with:
          repoToken: '${{ secrets.GITHUB_TOKEN }}'
          firebaseToken: '${{ secrets.FIREBASE_TOKEN }}'
          projectId: your-project-id
```

---

**This deployment guide ensures FDH can be reliably deployed across all platforms with proper configuration, monitoring, and security measures in place.**
