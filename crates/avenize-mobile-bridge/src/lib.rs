#![forbid(unsafe_code)]

//! Platform-neutral value contract for future Swift and Kotlin bindings.
//!
//! This crate deliberately has no FFI runtime dependency yet. It establishes
//! and tests the narrow API that a generated UniFFI adapter will expose.
//! Authentication, tenant authorization, networking and business writes stay
//! in the authoritative backend.

use avenize_core::{Money, MoneyError, WorkspaceSection, WorkspaceSectionError};

/// Stable mobile-facing workspace destinations.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum MobileWorkspaceSection {
    Overview,
    Finance,
    Customers,
    Projects,
    People,
    Inventory,
}

impl MobileWorkspaceSection {
    pub const fn key(self) -> &'static str {
        match self {
            Self::Overview => "overview",
            Self::Finance => "finance",
            Self::Customers => "customers",
            Self::Projects => "projects",
            Self::People => "people",
            Self::Inventory => "inventory",
        }
    }

    pub const fn label(self) -> &'static str {
        match self {
            Self::Overview => "Overview",
            Self::Finance => "Finance",
            Self::Customers => "Customers",
            Self::Projects => "Projects",
            Self::People => "People",
            Self::Inventory => "Inventory",
        }
    }
}

impl From<WorkspaceSection> for MobileWorkspaceSection {
    fn from(section: WorkspaceSection) -> Self {
        match section {
            WorkspaceSection::Overview => Self::Overview,
            WorkspaceSection::Finance => Self::Finance,
            WorkspaceSection::Customers => Self::Customers,
            WorkspaceSection::Projects => Self::Projects,
            WorkspaceSection::People => Self::People,
            WorkspaceSection::Inventory => Self::Inventory,
        }
    }
}

/// Explicit, serialisable failures safe to expose across a mobile boundary.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum MobileBridgeError {
    InvalidWorkspaceSection,
    InvalidCurrencyCode,
    CurrencyMismatch,
    Overflow,
}

/// Mobile-friendly monetary representation.
///
/// The bridge uses signed 64-bit minor units for interoperability. The core
/// retains i128 internally; values outside the bridge range are rejected
/// rather than truncated.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct MobileMoney {
    minor_units: i64,
    currency_code: String,
}

impl MobileMoney {
    /// Return the amount in the smallest currency unit.
    pub const fn minor_units(&self) -> i64 {
        self.minor_units
    }

    /// Return the validated three-letter uppercase currency code.
    pub fn currency_code(&self) -> &str {
        &self.currency_code
    }

    pub fn new(minor_units: i64, currency_code: String) -> Result<Self, MobileBridgeError> {
        let amount =
            Money::new(i128::from(minor_units), currency_code.clone()).map_err(map_money_error)?;
        Self::from_core(amount)
    }

    fn to_core(&self) -> Result<Money, MobileBridgeError> {
        Money::new(i128::from(self.minor_units), self.currency_code.clone())
            .map_err(map_money_error)
    }

    fn from_core(amount: Money) -> Result<Self, MobileBridgeError> {
        let minor_units =
            i64::try_from(amount.minor_units()).map_err(|_| MobileBridgeError::Overflow)?;
        Ok(Self {
            minor_units,
            currency_code: amount.currency_code().to_owned(),
        })
    }
}

/// Return the canonical workspace destinations in product navigation order.
///
/// Clients should use this list as the shared source of truth instead of
/// maintaining independent section lists that can drift across platforms.
pub fn workspace_sections() -> Vec<MobileWorkspaceSection> {
    WorkspaceSection::ALL.map(Into::into).to_vec()
}

/// Parse only canonical workspace keys; unknown values are errors, not a
/// silent fallback to Overview. This is safer for persisted mobile routes.
pub fn parse_workspace_section(key: String) -> Result<MobileWorkspaceSection, MobileBridgeError> {
    let section = WorkspaceSection::try_from_key(&key).map_err(|error| match error {
        WorkspaceSectionError::InvalidKey => MobileBridgeError::InvalidWorkspaceSection,
    })?;
    Ok(section.into())
}

pub fn money_add(left: MobileMoney, right: MobileMoney) -> Result<MobileMoney, MobileBridgeError> {
    let total = left
        .to_core()?
        .checked_add(&right.to_core()?)
        .map_err(map_money_error)?;
    MobileMoney::from_core(total)
}

pub fn money_subtract(
    left: MobileMoney,
    right: MobileMoney,
) -> Result<MobileMoney, MobileBridgeError> {
    let remaining = left
        .to_core()?
        .checked_sub(&right.to_core()?)
        .map_err(map_money_error)?;
    MobileMoney::from_core(remaining)
}

fn map_money_error(error: MoneyError) -> MobileBridgeError {
    match error {
        MoneyError::InvalidCurrencyCode => MobileBridgeError::InvalidCurrencyCode,
        MoneyError::CurrencyMismatch => MobileBridgeError::CurrencyMismatch,
        MoneyError::Overflow => MobileBridgeError::Overflow,
    }
}

#[cfg(test)]
mod tests {
    use super::{
        MobileBridgeError, MobileMoney, MobileWorkspaceSection, money_add, money_subtract,
        parse_workspace_section, workspace_sections,
    };
    use avenize_core::WorkspaceSection;

    #[test]
    fn exposes_workspace_sections_in_canonical_order() {
        assert_eq!(
            workspace_sections()
                .iter()
                .map(|section| section.key())
                .collect::<Vec<_>>(),
            WorkspaceSection::ALL.map(WorkspaceSection::key).to_vec()
        );
    }

    #[test]
    fn parses_every_canonical_workspace_key() {
        for section in workspace_sections() {
            assert_eq!(
                parse_workspace_section(section.key().to_owned()),
                Ok(section)
            );
        }
    }

    #[test]
    fn rejects_unknown_workspace_keys_instead_of_silently_falling_back() {
        for key in ["", "Finance", "payroll", "../finance"] {
            assert_eq!(
                parse_workspace_section(key.to_owned()),
                Err(MobileBridgeError::InvalidWorkspaceSection)
            );
        }
    }

    #[test]
    fn preserves_canonical_labels_and_keys() {
        assert_eq!(MobileWorkspaceSection::Finance.key(), "finance");
        assert_eq!(MobileWorkspaceSection::Finance.label(), "Finance");
    }

    #[test]
    fn exposes_only_validated_money_values_through_accessors() {
        let amount = MobileMoney::new(1_500, "NGN".to_owned()).unwrap();

        assert_eq!(amount.minor_units(), 1_500);
        assert_eq!(amount.currency_code(), "NGN");
    }

    #[test]
    fn adds_same_currency_money() {
        let left = MobileMoney::new(1_500, "NGN".to_owned()).unwrap();
        let right = MobileMoney::new(250, "NGN".to_owned()).unwrap();
        assert_eq!(
            money_add(left, right),
            Ok(MobileMoney::new(1_750, "NGN".to_owned()).unwrap())
        );
    }

    #[test]
    fn subtracts_same_currency_money() {
        let left = MobileMoney::new(1_500, "NGN".to_owned()).unwrap();
        let right = MobileMoney::new(250, "NGN".to_owned()).unwrap();
        assert_eq!(
            money_subtract(left, right),
            Ok(MobileMoney::new(1_250, "NGN".to_owned()).unwrap())
        );
    }

    #[test]
    fn rejects_mixed_currencies() {
        let left = MobileMoney::new(1_500, "NGN".to_owned()).unwrap();
        let right = MobileMoney::new(250, "USD".to_owned()).unwrap();
        assert_eq!(
            money_add(left, right),
            Err(MobileBridgeError::CurrencyMismatch)
        );
    }

    #[test]
    fn rejects_invalid_currency_codes() {
        assert_eq!(
            MobileMoney::new(100, "ngn".to_owned()),
            Err(MobileBridgeError::InvalidCurrencyCode)
        );
    }

    #[test]
    fn rejects_mixed_currency_subtraction() {
        let left = MobileMoney::new(1_500, "NGN".to_owned()).unwrap();
        let right = MobileMoney::new(250, "USD".to_owned()).unwrap();
        assert_eq!(
            money_subtract(left, right),
            Err(MobileBridgeError::CurrencyMismatch)
        );
    }

    #[test]
    fn detects_bridge_range_overflow() {
        let left = MobileMoney::new(i64::MAX, "NGN".to_owned()).unwrap();
        let right = MobileMoney::new(1, "NGN".to_owned()).unwrap();
        assert_eq!(money_add(left, right), Err(MobileBridgeError::Overflow));
    }

    #[test]
    fn rejects_results_that_exceed_the_mobile_integer_range() {
        let left = MobileMoney::new(i64::MAX, "NGN".to_owned()).unwrap();
        let right = MobileMoney::new(i64::MAX, "NGN".to_owned()).unwrap();
        assert_eq!(money_add(left, right), Err(MobileBridgeError::Overflow));
    }

    #[test]
    fn detects_subtraction_below_the_mobile_integer_range() {
        let left = MobileMoney::new(i64::MIN, "NGN".to_owned()).unwrap();
        let right = MobileMoney::new(1, "NGN".to_owned()).unwrap();
        assert_eq!(
            money_subtract(left, right),
            Err(MobileBridgeError::Overflow)
        );
    }
}
