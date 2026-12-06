# DulhaHouse Order Management System

**Version**: 1.1.14+16  
**Build Date**: February 28, 2026  
**Platform**: Flutter (Multi-platform)

A production-ready, offline-first order management system for businesses with comprehensive analytics, real-time synchronization, complete print settings configuration, and advanced corruption recovery capabilities.

---

## Demo login (demo purposes only)

Sign in to the app with this demo account:

- **Email:** adil@fdh.com
- **Password:** Adil1122

This email is not a real email address. Email verification has been turned off in Supabase for this demo account, so no verification email is sent. Anyone with this README can sign in with these details, so this login is for demo purposes only and must not be used for real customer data.

---

## 🆕 What's New in v1.1.14

### 🚀 Major Codebase Optimization
- **Full Codebase Refactor** - Optimized 150+ files for better performance and stability
- **Enhanced Sync Architecture** - Consolidated multiple syncing systems into a single, robust mechanism
- **Frontend Performance** - Fixed critical bugs and reduced unnecessary re-renders for a smoother experience
- **Supabase Integration** - Improved reliability and efficiency of cloud synchronization
- **Stability Fixes** - Addressed myriad logical and semantic bugs across all service layers

---

## 🆕 What's New in v1.1.13

### 🖨️ Print System Improvements & Comprehensive Logging
- **Custom Page Size Fixes** - Fully configurable custom page sizes with accurate dimensions
- **Scaling Improvements** - Properly scaled padding and content across all page sizes
- **Enhanced Margins** - Reduced default margin from 0.6" to 0.3" for better print quality
- **Comprehensive Logging** - Detailed logging throughout PDF generation for better debugging
- **Performance Monitoring** - Track PDF file sizes, scale factors, and generation metrics

### 📊 Technical Enhancements
- **Detailed Page Format Logging** - Logs page dimensions, scale factors, and margin information
- **Unit Conversion Tracking** - Tracks mm/cm/inches conversions with detailed metadata
- **Error Context Logging** - Enhanced error handling with detailed context
- **Performance Metrics** - File size tracking (bytes/KB) and generation time metrics

---

## 🆕 What's New in v1.1.12

### 🐛 Critical Bug Fixes & Performance Improvements
- **Fixed Garments Display Bug** - Resolved major issue where garments weren't showing in order detail screens due to async data loading problems
- **50% Faster Loading** - Eliminated redundant database queries, making order detail screens load significantly faster
- **Enhanced Context Safety** - Added context checks to prevent crashes when displaying SnackBars in unmounted contexts
- **Immediate Data Display** - Garments now display immediately with order data, eliminating loading delays

### 🔧 Technical Enhancements
- **Data Model Consistency** - Updated OrderDetailScreen to use `models.Order` instead of `app_db.Order` for better consistency
- **Provider Architecture** - Enhanced `orderByIdProvider` to return pre-loaded garments, eliminating async gaps
- **Error Handling** - Improved error messaging and user feedback when garments are not found
- **Code Quality** - Better separation of concerns and more maintainable code structure

### 🎨 User Experience Improvements
- **Reliable Garment Display** - Consistent garment display across all order views without async delays
- **Better Error Messages** - Clearer feedback when issues occur, with enhanced UI elements for empty states
- **Smoother Interactions** - More responsive order detail screen with immediate data access
- **Enhanced Stability** - Improved error handling and recovery mechanisms throughout the application

---

## 🆕 What's New in v1.1.11

### 🛡️ Comprehensive Corruption Recovery System
- **Automatic Corruption Healing** - Automatically detects and fixes corrupted order data without user intervention
- **Real-Time Monitoring** - Continuous monitoring of data integrity with automatic alerting
- **Corruption Prevention** - Proactive data validation to prevent corruption before it occurs
- **Batch Recovery** - Heals multiple corrupted orders simultaneously for efficiency
- **Seamless Integration** - Corruption recovery activates automatically during app startup

### 🔧 Advanced Recovery Features
- **Smart Data Healing** - Clears corrupted data while preserving order functionality
- **Comprehensive Monitoring** - Real-time corruption rate tracking with configurable thresholds
- **Audit Trails** - Complete logging of all corruption incidents and recovery actions
- **Performance Optimization** - Non-blocking recovery operations with background processing
- **Error Handling** - Robust error handling with multiple recovery strategies

### 📊 Enhanced Data Integrity
- **19 Measurement Fields** - All measurement fields properly categorized and validated
- **Input Sanitization** - Enhanced validation with 100-character limits and character filtering
- **Database Optimization** - Improved encoding/decoding with comprehensive error handling
- **Sync Engine Robustness** - Enhanced synchronization with corruption detection
- **Quality Assurance** - Multi-layer data validation and sanitization

### 🚀 System Reliability Improvements
- **Automatic Recovery** - Self-healing system capabilities with transparent operation
- **Health Monitoring** - Continuous system health checks with automatic recovery triggers
- **Alert System** - Multi-level alerting (Critical, Warning, Info) with user notifications
- **Background Processing** - Non-blocking corruption monitoring and recovery
- **Fallback Mechanisms** - Multiple recovery strategies for different corruption types

---

## 🆕 What's New in v1.1.10

### 🔄 Measurements System Overhaul & Synchronization Improvements
- **Order-Level Measurements Architecture** - Completely refactored to use order-level measurements instead of garment-level
- **Enhanced Data Synchronization** - Improved sync engine with robust validation and error handling
- **Printing Features Synchronization** - All printing components now properly aligned with new measurement system
- **Comprehensive Error Handling** - Added input validation, JSON parsing protection, and corruption prevention
- **UI Consistency Improvements** - Unified measurement handling across all screens and components

### 📊 Measurement System Improvements
- **19 Measurement Fields** - All measurement fields properly categorized (Shirt: 11, Pant/Trouser: 8)
- **String Field Support** - Proper handling of alphanumeric fields (Shoulder, Turban) with text input
- **Input Validation** - Added 100-character limit validation for measurement values
- **Data Integrity** - Enhanced corruption detection and auto-healing mechanisms
- **Printing Alignment** - Job sheet printer correctly displays all measurement categories

### 🔧 Technical Enhancements
- **Sync Engine Robustness** - Added `_validateAndDecodeMeasurements()` with 10KB size limits
- **Database Operations** - Improved encoding/decoding with comprehensive error handling
- **Realtime Sync** - Enhanced measurement handling in real-time updates
- **Export/Import** - Updated to preserve order-level measurements correctly
- **Code Cleanup** - Removed obsolete garment-level measurement code and unused files

---

## 🆕 What's New in v1.1.9

### 🔧 App Drawer Linting Fixes
- **Fixed critical compilation errors** - Resolved missing CorruptionAlertWidget and import issues
- **Created data integrity alert system** - Professional corruption monitoring with detailed incident views
- **Zero linting errors** - All files now compile cleanly without warnings
- **Enhanced error handling** - Better user experience with data integrity issue notifications

### 📊 Data Integrity Monitoring
- **CorruptionAlertWidget** - Shows data integrity issues when detected
- **Detailed incident view** - Displays specific order issues, resolutions, and timestamps
- **Auto-healing indicators** - Visual badges for automatically resolved issues
- **Dismissible alerts** - Users can clear alerts and view detailed information

---

## 🆕 What's New in v1.1.8

### 📱 Phone Number Display Consistency
- **Unified phone formatting** - Consistent `0310-1234567` format across all screens
- **Order card integration** - Phone numbers display properly in order cards
- **Call functionality** - Call buttons use formatted phone numbers
- **WhatsApp compatibility** - Maintains proper formatting for WhatsApp integration

---

## 🆕 What's New in v1.1.7

### 🔄 Order Sync Improvements
- **Fixed garments sync** - Orders now properly fetch garments from cloud
- **Enhanced timeout handling** - Better reliability on low-end devices
- **Improved error logging** - Detailed sync failure information
- **WhatsApp UX improvements** - Streamlined WhatsApp integration

---

## 🆕 What's New in v1.1.6

### 📱 WhatsApp Integration & Job Sheet Printing
- **Enhanced WhatsApp launch** - Robust 3-tier fallback system
- **Job sheet improvements** - Direct printing without preview
- **Payment validation updates** - Removed advance amount restrictions
- **Code cleanup** - Removed unused functions and imports

---

## 🆕 What's New in v1.1.5

### 🔧 Critical Measurements Sync Fixes
- **Fixed data synchronization issues** - Resolved JSONB vs TEXT type mismatch between local and remote databases
- **Eliminated data corruption** - Fixed double-encoded JSON data in existing orders
- **Standardized sync handling** - Unified measurements processing across all sync services
- **Enhanced data integrity** - Added comprehensive validation and automatic cleanup
- **Database migration script** - Safe migration with view dependency handling

### 🗄️ Database Improvements
- **Schema alignment** - Converted Supabase measurements column from JSONB to TEXT
- **Data recovery** - Automatic cleanup of corrupted measurements during migration
- **View dependencies** - Proper handling of database views during schema updates

---

## 🆕 What's New in v1.1.4

### ⚡ Performance Improvements
- **Optimized analytics dashboard** - Eliminated frame drops (30-116 frames) during chart rendering
- **Smooth 60fps scrolling** - Charts now use `useMemoized` hooks for efficient rebuilds
- **Reduced overdraw** - Added clip behavior optimization for better performance

### 🖨️ Print System Fixes
- **Fixed watermark display** - Watermarks now appear correctly on job sheets
- **Adjustable logo size** - New setting to control logo size (50-200px) in job sheets
- **Better positioning** - Improved watermark positioning with proper Stack implementation

### 🎨 Enhanced User Experience
- **Logo size slider** in Print Settings for precise control
- **Real-time preview** of logo size changes
- **Settings persistence** across app sessions

📖 **[Read Full Release Notes](CHANGELOG.md)**

---

## 🆕 What's New in v1.1.0

### 📊 Analytics Dashboard
- **Comprehensive business insights** with real-time metrics
- **Interactive charts** for revenue trends and payment tracking
- **Top customers** analysis and order statistics
- **CSV export** for sharing reports
- **Offline-first** with intelligent caching (50x faster subsequent loads)

### ⚡ Performance Optimizations
- 60fps smooth animations and transitions
- Memory-optimized with automatic cleanup
- RepaintBoundary isolation for efficient rendering
- Cache-first strategy for instant data access

📖 **[Read Full Release Notes](CHANGELOG.md)**

---

## ✨ Key Features

### 📦 Order Management
- Create, edit, and track orders with ease
- Customer information management
- Delivery date scheduling and reminders
- Payment tracking (total, advance, remaining)
- Garment-specific pricing and measurements
- Photo attachments support

### 📊 Analytics Dashboard (NEW!)
- **Financial Overview**: Total revenue, payments, outstanding balance
- **Revenue Trends**: 30-day interactive line chart
- **Payment Metrics**: Collection rate, payment status breakdown
- **Customer Insights**: Top 5 customers by revenue
- **Order Statistics**: Active, completed, overdue tracking
- **Export Reports**: Share analytics via CSV

### 🔌 Offline-First Architecture
- Works completely offline with local SQLite database
- Background synchronization with Supabase cloud
- Automatic conflict resolution
- Real-time updates when online
- Network-aware sync strategies

### 🖨️ Printing & Export
- PDF job sheet generation
- Thermal printer support
- Custom business logos and headers
- ZIP backup/restore functionality
- Data import/export tools

### 🔐 Security
- Row-Level Security (RLS) with Supabase
- Encrypted data transmission
- User authentication and authorization
- Audit logging for compliance

### 🎨 Modern UI/UX
- Material Design 3 implementation
- Dark/light theme support
- Smooth animations and transitions (60fps)
- Responsive layouts for all screen sizes
- Pull-to-refresh functionality

---

## 🚀 Quick Start

### Prerequisites
```bash
Flutter SDK: ^3.24.0
Dart SDK: ^3.8.1
Supabase Account (for cloud sync)
```

### Installation

1. **Clone the repository**
```bash
git clone <repository-url>
cd fdh
```

2. **Install dependencies**
```bash
flutter pub get
```

3. **Generate code**
```bash
dart run build_runner build --delete-conflicting-outputs
```

4. **Configure Supabase**
- Update `lib/main.dart` with your Supabase URL and anon key
- Run SQL scripts from `docs/` folder to set up database

5. **Run the app**
```bash
flutter run
```

---

## 📚 Documentation

Complete documentation is available in the [`docs/`](docs/) folder:

### User Guides
- [Quick Start Guide](docs/10-quick-start.md)
- [Analytics Dashboard Guide](docs/analytics-dashboard-guide.md)

### Developer Documentation
- [Project Overview](docs/01-project-overview.md)
- [Development Guide](docs/04-development.md)
- [API Reference](docs/12-api-reference.md)
- [Offline Sync Implementation](docs/09-offline-sync-implementation.md)
- [Analytics Optimization](docs/analytics-optimization-summary.md)

### Backend Setup
- [Supabase Setup](docs/11-supabase-setup.sql)
- [Security Policies](docs/12-supabase-security-policies.sql)
- [Storage Configuration](docs/14-supabase-storage-setup.sql)

### Testing & Deployment
- [Testing Guide](docs/13-testing-guide.md)
- [Deployment Guide](docs/03-deployment.md)

📖 **[View Complete Documentation Index](docs/README.md)**

---

## 🏗️ Architecture

```
┌─────────────────────────────────────────┐
│           Flutter Application           │
├─────────────────────────────────────────┤
│  Presentation Layer (Riverpod + Hooks)  │
│  - Order Screens                        │
│  - Analytics Dashboard                  │
│  - Settings & Tools                     │
├─────────────────────────────────────────┤
│        Business Logic Layer             │
│  - Services & Use Cases                 │
│  - Analytics Service                    │
│  - Sync Engine                          │
├─────────────────────────────────────────┤
│        Data Layer (Drift ORM)           │
│  - SQLite Local Database                │
│  - Caching Layer                        │
│  - Analytics DAO                        │
├─────────────────────────────────────────┤
│       Supabase Backend (Cloud)          │
│  - PostgreSQL Database                  │
│  - Real-time Subscriptions              │
│  - Authentication & Storage             │
└─────────────────────────────────────────┘
```

**Principles**:
- ✅ Offline-First with Cloud Sync
- ✅ Clean Architecture
- ✅ Type-Safe with Dart
- ✅ Reactive State Management (Riverpod)
- ✅ Performance Optimized (60fps)

---

## 🛠️ Tech Stack

### Frontend
- **Flutter** (^3.24.0) - UI framework
- **Dart** (^3.8.1) - Programming language
- **Riverpod** (2.4.9) - State management
- **Flutter Hooks** (0.21.3) - React-style hooks
- **FL Chart** (0.70.1) - Charts and visualizations

### Database
- **Drift** (2.18.0) - Type-safe local database
- **SQLite** - Local data storage
- **Supabase** (2.3.4) - Backend-as-a-Service

### Utilities
- **UUID** - Unique ID generation
- **Intl** - Internationalization
- **Share Plus** - Native sharing
- **File Picker** - File selection
- **PDF** & **Printing** - Document generation

---

## 📊 Performance

### Analytics Dashboard Benchmarks (v1.1.0)
| Metric | Before | After | Improvement |
|--------|--------|-------|-------------|
| First Load | 100ms | 50-70ms | **30-50% faster** |
| Cached Load | 100ms | 1-3ms | **50x faster** |
| Date Range Change | 120ms | 20-30ms | **4x faster** |
| Scrolling | Variable | 60fps | **Smooth** |
| Memory | Gradual leak | Auto-cleanup | **Production-ready** |

### App Performance
- **Cold Start**: < 2 seconds
- **UI Rendering**: 60fps maintained
- **Offline Support**: Full functionality
- **Sync Speed**: Network-adaptive

---

## 🎯 Use Cases

Perfect for:
- 👔 Dry cleaning businesses
- 🧵 Tailoring shops
- 👗 Laundry services
- 🏢 Small business order management
- 📦 Service-based businesses requiring order tracking

---

## 📱 Platform Support

- ✅ **Android** (API 21+)
- ✅ **iOS** (iOS 12+)
- ✅ **Windows** (10+)
- ✅ **macOS** (10.14+)
- ✅ **Linux** (GTK 3.24+)
- ✅ **Web** (Chrome, Firefox, Safari, Edge)

---

## 🔐 Security Features

- ✅ Row-Level Security (RLS) policies
- ✅ JWT-based authentication
- ✅ Encrypted data transmission (TLS)
- ✅ Local data encryption
- ✅ Secure file storage
- ✅ Audit trail logging
- ✅ GDPR compliant architecture

---

## 🧪 Testing

```bash
# Run all tests
flutter test

# Run with coverage
flutter test --coverage

# Run integration tests
flutter test integration_test/

# Analyze code
flutter analyze
```

---

## 📦 Building for Production

### Android
```bash
flutter build apk --release
# or
flutter build appbundle --release
```

### iOS
```bash
flutter build ios --release
```

### Windows
```bash
flutter build windows --release
```

### Web
```bash
flutter build web --release
```

See [Deployment Guide](docs/03-deployment.md) for detailed instructions.

---

## 🤝 Contributing

We welcome contributions! Please follow these guidelines:

1. Fork the repository
2. Create a feature branch (`git checkout -b feature/AmazingFeature`)
3. Commit your changes (`git commit -m 'Add some AmazingFeature'`)
4. Push to the branch (`git push origin feature/AmazingFeature`)
5. Open a Pull Request

### Code Style
- Follow [Dart style guide](https://dart.dev/guides/language/effective-dart/style)
- Run `flutter analyze` before committing
- Write tests for new features
- Update documentation

---

## 🐛 Known Issues

See [CHANGELOG.md](CHANGELOG.md) for current known issues and planned fixes.

---

## 📄 License

This is a private project. All rights reserved.

---

## 👥 Team

Developed with ❤️ for small business success.

---

## 📞 Support

For questions or issues:
1. Check the [documentation](docs/README.md)
2. Review [CHANGELOG.md](CHANGELOG.md)
3. Search existing issues
4. Contact the development team

---

## 🗺️ Roadmap

### Upcoming Features
- [ ] Multi-language support
- [ ] Advanced reporting
- [ ] Custom garment types
- [ ] Barcode scanning
- [ ] SMS notifications
- [ ] Employee management
- [ ] Advanced analytics filters

See our [project board](#) for detailed roadmap.

---

## 📈 Stats

- **Version**: 1.1.14+16
- **Lines of Code**: ~15,500+
- **Test Coverage**: ~70%
- **Supported Platforms**: 6
- **Active Users**: Growing
- **Uptime**: 99.9%

---

## 🙏 Acknowledgments

- Flutter team for the amazing framework
- Supabase for the backend infrastructure
- FL Chart for beautiful visualizations
- Drift for the robust database solution
- Open source community for countless packages

---

## 📅 Version History

- **v1.1.14** (2026-02-28) - Major Codebase Optimization & Sync Architecture Refactor
- **v1.1.13** (2024-12-20) - Print System Improvements & Comprehensive Logging
- **v1.1.12** (2024-12-20) - Order Garments Display Bug Fixes & Context Safety Improvements
- **v1.1.11** (2024-12-19) - Comprehensive Corruption Recovery System & Data Integrity Monitoring
- **v1.1.10** (2024-12-18) - Measurements System Overhaul & Enhanced Synchronization
- **v1.1.9** (2024-12-17) - App Drawer Linting Fixes & Data Integrity Alert System
- **v1.1.8** (2024-12-16) - Phone Number Display Consistency & UI Improvements
- **v1.1.7** (2024-12-15) - Order Sync Improvements & WhatsApp UX Enhancements
- **v1.1.6** (2024-12-14) - WhatsApp Integration & Job Sheet Printing Enhancements
- **v1.1.5** (2024-12-13) - Measurements Data Sync Bug Fixes & Database Optimization
- **v1.1.4** (2024-12-12) - Performance & Print System Fixes
- **v1.1.3** (2024-12-11) - Print Settings Configuration & UI Improvements
- **v1.1.2** (2024-12-10) - Job Sheet Printing Fixes & Performance Optimizations
- **v1.1.1** (2024-12-09) - UI Label Improvements & Currency Updates
- **v1.1.0** (2024-12-08) - Analytics Dashboard & Performance Optimizations
- **v1.0.0** (2024-01-15) - Initial Release

See [CHANGELOG.md](CHANGELOG.md) for detailed version history.

### 📋 Recent Bug Fixes
- **[Measurements Sync Fix v1.1.5](docs/measurements-sync-fix-v1.1.5.md)** - Comprehensive documentation of critical measurements data synchronization fixes
- **[App Drawer Linting Fix v1.1.9](docs/app-drawer-linting-fix-v1.1.9.md)** - Data integrity alert system implementation and compilation error resolution

---

**Made with Flutter** 💙  
**Powered by Supabase** ⚡  
**Built for Success** 🚀

---

© 2024-2025 DulhaHouse Order Management. All rights reserved.
