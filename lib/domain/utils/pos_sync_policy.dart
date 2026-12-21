/// Default for server POS sync.
///
/// POS data (sales, catalog, stock) stays on the device. The server is used
/// for authentication and account/license checks only, so server POS sync is
/// off by default. The sync code stays in the app for later use.
const bool serverPosSyncEnabledDefault = false;
