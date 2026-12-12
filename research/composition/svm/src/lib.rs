//! Isolated composition canaries; never use these builds for custody.
#[cfg(not(feature = "asset-notes-v2"))]
mod v1;
#[cfg(feature = "asset-notes-v2")]
mod v2;
