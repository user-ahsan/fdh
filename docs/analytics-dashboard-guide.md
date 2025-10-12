# Analytics Dashboard Guide

## Overview

The Analytics Dashboard provides comprehensive financial and operational insights for your DulhaHouse dry cleaning business. It displays real-time metrics, trends, and visualizations to help you make data-driven decisions.

## Features

### 1. **Financial Overview**
- **Total Revenue**: Sum of all order totals
- **Total Paid**: Total payments collected from customers
- **Remaining Amount**: Outstanding payments pending
- **Average Order Value**: Mean order value across all orders
- **Period-based Revenue**: Today, this week, and this month revenue snapshots

### 2. **Order Statistics**
- **Total Orders**: Count of all orders in the system
- **Active Orders**: Orders not yet completed
- **Completed Orders**: Successfully finished orders
- **Overdue Orders**: Active orders past their delivery date
- **Completion Rate**: Percentage of completed vs total orders

### 3. **Revenue Trend Chart**
- **30-Day Trend**: Visual line chart showing daily revenue and payments
- **Dual Lines**: Blue line for revenue, green line for payments received
- **Interactive Tooltips**: Hover over data points to see exact values
- **Area Fill**: Shaded areas under lines for better visualization

### 4. **Payment Collection Metrics**
- **Collection Rate**: Percentage of total revenue collected
- **Pie Chart**: Visual breakdown of collected vs pending amounts
- **Payment Status Breakdown**:
  - Fully Paid Orders
  - Partially Paid Orders
  - Unpaid Orders

### 5. **Top Customers**
- **Top 5 Customers**: Ranked by total revenue contribution
- **Customer Details**: Name, phone, order count
- **Financial Metrics**: Total revenue and outstanding balance per customer
- **Quick Identification**: Numbered ranking system

### 6. **Orders by Status**
- **Status Breakdown**: Distribution of orders across different statuses
- **Progress Bars**: Visual representation of each status percentage
- **Count and Value**: Number of orders and total value per status

## Accessing the Dashboard

1. **From App Drawer**:
   - Open the app
   - Tap the hamburger menu (☰) in the top-left
   - Select "Analytics Dashboard"

2. **Navigation**:
   - The dashboard is accessible from any screen via the drawer

## Date Range Filters

The dashboard supports multiple date range options:

### Preset Ranges
- **Today**: Current day's data only
- **This Week**: From Monday to current day
- **This Month**: From 1st of month to current day
- **3 Months**: Last 90 days
- **6 Months**: Last 180 days
- **This Year**: From January 1st to current day
- **All Time**: Complete historical data (default)

### Changing Date Range
1. Tap the calendar icon (📅) in the app bar
2. Select desired date range from the menu
3. Dashboard automatically updates with filtered data

## Refreshing Data

### Manual Refresh
- Tap the refresh icon (🔄) in the app bar
- Or pull down on the dashboard to trigger refresh

### Auto-Refresh
- Data automatically updates when:
  - New orders are created
  - Orders are updated or completed
  - Payments are recorded
  - App returns from background

## Export Analytics Report

### Creating a Report
1. Tap the share icon (📤) in the app bar
2. System generates a CSV report with:
   - Financial summary
   - Order statistics
   - Top customers list
   - Daily revenue trend (30 days)

### Report Contents
The exported CSV includes:
- Generated timestamp
- Financial metrics (revenue, paid, remaining, collection rate)
- Order counts (total, active, completed, overdue)
- Completion rate
- Top customers with detailed breakdowns
- 30-day daily revenue trend

### Sharing Options
After generation, you can:
- Share via email
- Save to files
- Send through messaging apps
- Upload to cloud storage

## Understanding Key Metrics

### Collection Rate
```
Collection Rate = (Total Paid / Total Revenue) × 100
```
- **Good**: > 80% (most payments collected)
- **Average**: 60-80% (some pending payments)
- **Needs Attention**: < 60% (many outstanding payments)

### Completion Rate
```
Completion Rate = (Completed Orders / Total Orders) × 100
```
- **Healthy**: > 70% (efficient order processing)
- **Average**: 50-70% (normal backlog)
- **Review Needed**: < 50% (high pending orders)

### Average Order Value
```
Average Order Value = Total Revenue / Total Orders
```
- Helps identify pricing trends
- Track business growth over time
- Compare across different periods

## Performance Tips

### Optimal Performance
- **Use Specific Date Ranges**: Narrow ranges load faster
- **Regular Sync**: Keep data synced for accurate analytics
- **Periodic Refresh**: Refresh dashboard periodically for latest data

### Best Practices
1. **Daily Check**: Review "Today" metrics each morning
2. **Weekly Review**: Check "This Week" trends on Fridays
3. **Monthly Analysis**: Review "This Month" data at month end
4. **Export Reports**: Save monthly reports for record-keeping

## Analytics Data Sources

All analytics are calculated from:
- **Local Database**: Primary source for fast access
- **Real-time Updates**: Sync with Supabase cloud
- **Offline Support**: Works without internet (local data only)

### Data Accuracy
- **Instant Updates**: New orders reflect immediately
- **Soft Deletes**: Deleted orders excluded from calculations
- **UTC Timestamps**: All dates normalized to UTC for consistency

## Troubleshooting

### Dashboard Not Loading
1. Check internet connection
2. Tap refresh button
3. Restart app if persists
4. Ensure database sync is working

### Incorrect Data
1. Pull to refresh dashboard
2. Check date range filter
3. Verify orders are synced
4. Confirm no pending sync operations

### Missing Charts
1. Ensure at least 2 days of data exists
2. Check if orders have valid dates
3. Verify date range includes orders
4. Restart app to reload data

### Slow Performance
1. Use narrower date ranges
2. Clear app cache (Settings > Tools)
3. Reduce background apps
4. Update to latest app version

## Advanced Features

### Revenue Trend Analysis
- **Pattern Recognition**: Identify busy days/weeks
- **Seasonal Trends**: Compare months year-over-year
- **Growth Tracking**: Monitor revenue growth trends

### Customer Insights
- **VIP Identification**: Top customers by revenue
- **Outstanding Tracking**: Customers with pending payments
- **Loyalty Metrics**: Track repeat customer orders

### Operational Metrics
- **Delivery Performance**: Track overdue orders
- **Order Flow**: Monitor active vs completed ratio
- **Payment Collection**: Identify collection bottlenecks

## Data Privacy & Security

### Local Storage
- All analytics computed locally
- No external analytics services
- Data stays on your device

### Cloud Sync (if enabled)
- Encrypted transmission to Supabase
- Row-level security enforced
- Only your data accessible

### Export Security
- CSV exports contain sensitive data
- Share responsibly
- Use secure channels for transmission
- Delete exports after use

## Future Enhancements

Planned features for future versions:
- Custom date range picker
- Export to PDF format
- Garment type analytics
- Staff performance metrics (if multi-user)
- Predictive analytics
- Comparison mode (period vs period)
- Email scheduled reports

## Support

For issues or questions:
1. Check this guide first
2. Review app documentation
3. Contact support team
4. Submit feedback through app

---

**Last Updated**: October 2025  
**Version**: 1.0.0  
**Compatible with**: DulhaHouse Order Management v1.0.0+

