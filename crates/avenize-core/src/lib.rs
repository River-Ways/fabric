#![forbid(unsafe_code)]

//! Platform-neutral primitives for Avenize clients.
//!
//! This crate must not contain UI code, network credentials, database access,
//! or privileged authorization decisions. Server-side services remain
//! authoritative for tenant access and business transactions.

/// A monetary amount represented in the smallest currency unit.
///
/// The currency code is carried with the amount so values in different
/// currencies cannot be combined accidentally. This type deliberately does
/// not perform exchange-rate conversion, rounding policy, tax calculation,
/// or payment-state transitions; those remain explicit domain operations.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Money {
    minor_units: i128,
    currency_code: String,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub enum MoneyError {
    InvalidCurrencyCode,
    CurrencyMismatch,
    Overflow,
}

impl Money {
    /// Construct an amount using a three-letter ASCII currency code.
    ///
    /// This validates the shape of the code, not membership in a particular
    /// ISO 4217 release. Callers must obtain supported currencies from the
    /// authoritative Avenize currency catalogue.
    pub fn new(minor_units: i128, currency_code: impl Into<String>) -> Result<Self, MoneyError> {
        let currency_code = currency_code.into();
        if currency_code.len() != 3 || !currency_code.bytes().all(|byte| byte.is_ascii_uppercase())
        {
            return Err(MoneyError::InvalidCurrencyCode);
        }

        Ok(Self {
            minor_units,
            currency_code,
        })
    }

    pub fn minor_units(&self) -> i128 {
        self.minor_units
    }

    pub fn currency_code(&self) -> &str {
        &self.currency_code
    }

    pub fn checked_add(&self, other: &Self) -> Result<Self, MoneyError> {
        self.checked_combine(other, i128::checked_add)
    }

    /// Subtract an amount without allowing currency mixing or integer wraparound.
    pub fn checked_sub(&self, other: &Self) -> Result<Self, MoneyError> {
        self.checked_combine(other, i128::checked_sub)
    }

    fn checked_combine(
        &self,
        other: &Self,
        operation: fn(i128, i128) -> Option<i128>,
    ) -> Result<Self, MoneyError> {
        if self.currency_code != other.currency_code {
            return Err(MoneyError::CurrencyMismatch);
        }

        let minor_units =
            operation(self.minor_units, other.minor_units).ok_or(MoneyError::Overflow)?;

        Ok(Self {
            minor_units,
            currency_code: self.currency_code.clone(),
        })
    }
}

#[cfg(test)]
mod tests {
    use super::{Money, MoneyError};

    #[test]
    fn adds_amounts_only_when_currency_matches() {
        let left = Money::new(1_500, "USD").expect("valid currency shape");
        let right = Money::new(250, "USD").expect("valid currency shape");

        let total = left.checked_add(&right).expect("same currency");

        assert_eq!(total.minor_units(), 1_750);
        assert_eq!(total.currency_code(), "USD");
    }

    #[test]
    fn subtracts_amounts_without_losing_currency() {
        let balance = Money::new(1_500, "USD").expect("valid currency shape");
        let debit = Money::new(250, "USD").expect("valid currency shape");

        let remaining = balance.checked_sub(&debit).expect("same currency");

        assert_eq!(remaining.minor_units(), 1_250);
        assert_eq!(remaining.currency_code(), "USD");
    }

    #[test]
    fn rejects_mixed_currency_addition_and_subtraction() {
        let usd = Money::new(1_500, "USD").expect("valid currency shape");
        let eur = Money::new(250, "EUR").expect("valid currency shape");

        assert_eq!(usd.checked_add(&eur), Err(MoneyError::CurrencyMismatch));
        assert_eq!(usd.checked_sub(&eur), Err(MoneyError::CurrencyMismatch));
    }

    #[test]
    fn rejects_invalid_currency_code_shape() {
        assert_eq!(Money::new(100, "usd"), Err(MoneyError::InvalidCurrencyCode));
        assert_eq!(Money::new(100, "US"), Err(MoneyError::InvalidCurrencyCode));
    }

    #[test]
    fn detects_addition_overflow() {
        let max = Money::new(i128::MAX, "USD").expect("valid currency shape");
        let one = Money::new(1, "USD").expect("valid currency shape");

        assert_eq!(max.checked_add(&one), Err(MoneyError::Overflow));
    }

    #[test]
    fn detects_subtraction_overflow() {
        let min = Money::new(i128::MIN, "USD").expect("valid currency shape");
        let one = Money::new(1, "USD").expect("valid currency shape");

        assert_eq!(min.checked_sub(&one), Err(MoneyError::Overflow));
    }
}

/// Stable destinations shared by Avenize desktop navigation.
///
/// This is a platform-neutral identifier only: rendering, focus management,
/// keyboard bindings and accessibility semantics remain responsibilities of
/// each client UI. Keep variants stable so persisted preferences and telemetry
/// do not depend on display labels.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash)]
pub enum WorkspaceSection {
    Overview,
    Finance,
    Customers,
    Projects,
    People,
    Inventory,
}

/// Error returned when an untrusted workspace key is not canonical.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum WorkspaceSectionError {
    InvalidKey,
}

impl WorkspaceSection {
    /// Parse only a canonical persisted key. Use this at trust boundaries and
    /// FFI edges; unlike the compatibility parser, it never silently falls
    /// back to Overview.
    pub fn try_from_key(key: &str) -> Result<Self, WorkspaceSectionError> {
        match key {
            "overview" => Ok(Self::Overview),
            "finance" => Ok(Self::Finance),
            "customers" => Ok(Self::Customers),
            "projects" => Ok(Self::Projects),
            "people" => Ok(Self::People),
            "inventory" => Ok(Self::Inventory),
            _ => Err(WorkspaceSectionError::InvalidKey),
        }
    }

    /// Canonical navigation order shared by Avenize clients.
    pub const ALL: [Self; 6] = [
        Self::Overview,
        Self::Finance,
        Self::Customers,
        Self::Projects,
        Self::People,
        Self::Inventory,
    ];

    /// Stable, human-readable label for navigation and accessible naming.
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

    /// Resolve an untrusted persisted identifier without panicking.
    ///
    /// Unknown values intentionally resolve to Overview so the UI never
    /// renders a blank or mismatched selected destination.
    pub fn from_key(key: &str) -> Self {
        match key {
            "overview" => Self::Overview,
            "finance" => Self::Finance,
            "customers" => Self::Customers,
            "projects" => Self::Projects,
            "people" => Self::People,
            "inventory" => Self::Inventory,
            _ => Self::Overview,
        }
    }

    /// Stable machine key; do not use display labels as persisted identifiers.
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
}

/// Backwards-compatible name for the desktop client while all clients migrate
/// to the shared workspace navigation contract.
pub type DesktopSection = WorkspaceSection;

#[cfg(test)]
mod navigation_tests {
    use super::WorkspaceSection;

    #[test]
    fn exposes_all_sections_in_canonical_order() {
        assert_eq!(
            WorkspaceSection::ALL.map(WorkspaceSection::key),
            [
                "overview",
                "finance",
                "customers",
                "projects",
                "people",
                "inventory"
            ]
        );
    }

    #[test]
    fn section_keys_round_trip() {
        for section in WorkspaceSection::ALL {
            assert_eq!(WorkspaceSection::from_key(section.key()), section);
        }
    }

    #[test]
    fn unknown_or_malformed_keys_fall_back_to_overview() {
        for key in ["", "Finance", "payroll", "../finance", "unknown"] {
            assert_eq!(WorkspaceSection::from_key(key), WorkspaceSection::Overview);
        }
    }

    #[test]
    fn strict_parser_accepts_every_canonical_key() {
        for section in WorkspaceSection::ALL {
            assert_eq!(WorkspaceSection::try_from_key(section.key()), Ok(section));
        }
    }

    #[test]
    fn strict_parser_rejects_unknown_and_malformed_keys() {
        for key in ["", "Finance", "payroll", "../finance", "unknown"] {
            assert_eq!(
                WorkspaceSection::try_from_key(key),
                Err(super::WorkspaceSectionError::InvalidKey)
            );
        }
    }

    #[test]
    fn labels_are_not_used_as_machine_keys() {
        assert_eq!(WorkspaceSection::Finance.label(), "Finance");
        assert_eq!(WorkspaceSection::Finance.key(), "finance");
    }
}
