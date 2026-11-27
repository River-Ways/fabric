#![forbid(unsafe_code)]

//! Early interactive shell only. Values are illustrative and no business data,
//! authentication, network access, or write operations are connected.

use avenize_core::DesktopSection;
use gpui::{
    actions, App, Bounds, Context, FocusHandle, KeyBinding, Render, Role, SharedString, Window,
    WindowBounds, WindowOptions, div, prelude::*, px, rgb, size,
};
pub mod design_tokens;
use design_tokens::{
    BRAND_ACCENT, BRAND_PRIMARY, CHROME_BACKGROUND, CHROME_HOVER, CHROME_SURFACE, CHROME_TEXT,
    CHROME_TEXT_SECONDARY, LIGHT_BORDER, LIGHT_PAGE, LIGHT_SURFACE, LIGHT_TEXT,
    METAL_GOLD, METAL_SILVER,
    LIGHT_TEXT_MUTED, LIGHT_TEXT_SECONDARY,
};
use gpui_platform::application;

actions!(avenize_desktop, [Tab, TabPrev]);

struct AvenizeDesktop {
    focus_handle: FocusHandle,
    workspace_name: SharedString,
    selected_section: DesktopSection,
}

impl AvenizeDesktop {
    fn new(window: &mut Window, cx: &mut Context<Self>) -> Self {
        let focus_handle = cx.focus_handle();
        window.focus(&focus_handle, cx);

        Self {
            focus_handle,
            workspace_name: "Your business".into(),
            selected_section: DesktopSection::Overview,
        }
    }

    fn on_tab(&mut self, _: &Tab, window: &mut Window, cx: &mut Context<Self>) {
        window.focus_next(cx);
    }

    fn on_tab_prev(&mut self, _: &TabPrev, window: &mut Window, cx: &mut Context<Self>) {
        window.focus_prev(cx);
    }

    fn select_section(&mut self, section: DesktopSection, cx: &mut Context<Self>) {
        if self.selected_section != section {
            self.selected_section = section;
            cx.notify();
        }
    }
}

impl Render for AvenizeDesktop {
    fn render(&mut self, _window: &mut Window, cx: &mut Context<Self>) -> impl IntoElement {
        let selected_section = self.selected_section;

        div()
            .id("avenize-desktop-root")
            .track_focus(&self.focus_handle)
            .on_action(cx.listener(Self::on_tab))
            .on_action(cx.listener(Self::on_tab_prev))
            .flex()
            .flex_row()
            .size_full()
            .bg(rgb(LIGHT_PAGE))
            .text_color(rgb(LIGHT_TEXT))
            .child(
                div()
                    .id("primary-navigation")
                    .role(Role::Navigation)
                    .aria_label("Primary navigation")
                    .flex()
                    .flex_col()
                    .flex_shrink_0()
                    .w(px(244.0))
                    .gap_3()
                    .p_5()
                    .bg(rgb(CHROME_BACKGROUND))
                    .child(
                        div()
                            .text_xl()
                            .text_color(rgb(BRAND_ACCENT))
                            .child("AVENIZE"),
                    )
                    .child(
                        div()
                            .text_sm()
                            .text_color(rgb(METAL_SILVER))
                            .child("Business OS"),
                    )
                    .child(
                        div()
                            .mt_6()
                            .text_sm()
                            .text_color(rgb(METAL_GOLD))
                            .child("Workspace"),
                    )
                    .children(DesktopSection::ALL.into_iter().map(|section| {
                        sidebar_item(section, section == selected_section, cx)
                    }))
                    .child(
                        div()
                            .mt_6()
                            .text_xs()
                            .text_color(rgb(LIGHT_TEXT_MUTED))
                            .child("Desktop preview"),
                    ),
            )
            .child(
                div()
                    .id("main-content")
                    .role(Role::Main)
                    .aria_label("Main workspace")
                    .flex()
                    .flex_col()
                    .flex_1()
                    .gap_5()
                    .p_6()
                    .child(
                        div()
                            .flex()
                            .flex_row()
                            .justify_between()
                            .child(
                                div()
                                    .flex()
                                    .flex_col()
                                    .gap_1()
                                    .child(
                                        div()
                                            .text_sm()
                                            .text_color(rgb(LIGHT_TEXT_SECONDARY))
                                            .child(format!(
                                                "{}  /  {}",
                                                self.workspace_name,
                                                selected_section.label()
                                            )),
                                    )
                                    .child(
                                        div()
                                            .id("page-heading")
                                            .role(Role::Heading)
                                            .aria_level(1)
                                            .text_2xl()
                                            .child(section_heading(selected_section)),
                                    ),
                            )
                            .child(
                                div()
                                    .bg(rgb(CHROME_HOVER))
                                    .rounded_lg()
                                    .p_3()
                                    .text_sm()
                                    .text_color(rgb(METAL_GOLD))
                                    .border_1()
                                    .border_color(rgb(METAL_GOLD))
                                    .child("Preview · Not connected"),
                            ),
                    )
                    .child(
                        div()
                            .text_sm()
                            .text_color(rgb(LIGHT_TEXT_SECONDARY))
                            .child(section_description(selected_section)),
                    )
                    .child(
                        div()
                            .id("key-metrics")
                            .role(Role::Group)
                            .aria_label("Key metrics")
                            .flex()
                            .flex_row()
                            .gap_3()
                            .children(section_metrics(selected_section).into_iter().map(
                                |(label, detail)| metric_card(label, "—", detail),
                            )),
                    )
                    .child(
                        div()
                            .id("attention-panel")
                            .role(Role::Region)
                            .aria_label(section_attention_title(selected_section))
                            .flex()
                            .flex_col()
                            .gap_3()
                            .bg(rgb(LIGHT_SURFACE))
                            .rounded_lg()
                            .p_5()
                            .child(div().text_lg().child(section_attention_title(selected_section)))
                            .child(
                                div()
                                    .text_sm()
                                    .text_color(rgb(LIGHT_TEXT_SECONDARY))
                                    .child(section_attention_copy(selected_section)),
                            )
                            .child(attention_list(selected_section)),
                    )
                    .child(
                        div()
                            .text_xs()
                            .text_color(rgb(LIGHT_TEXT_MUTED))
                            .child("Illustrative interface. No live business records or write operations."),
                    ),
            )
    }
}

fn sidebar_item(
    section: DesktopSection,
    selected: bool,
    cx: &mut Context<AvenizeDesktop>,
) -> impl IntoElement {
    let background = if selected { BRAND_PRIMARY } else { CHROME_SURFACE };
    let foreground = if selected { CHROME_BACKGROUND } else { CHROME_TEXT_SECONDARY };

    div()
        .id(section.key())
        .role(Role::Button)
        .aria_label(section.label())
        .aria_description(if selected { "Current section" } else { "Opens this section" })
        .focusable()
        .tab_stop(true)
        .focus_visible(|style| style.border_color(rgb(BRAND_ACCENT)))
        .hover(|style| style.bg(rgb(CHROME_HOVER)))
        .cursor_pointer()
        .w_full()
        .px_3()
        .py_3()
        .rounded_md()
        .border_2()
        .border_color(rgb(if selected { BRAND_ACCENT } else { CHROME_SURFACE }))
        .bg(rgb(if selected { BRAND_ACCENT } else { background }))
        .text_color(rgb(foreground))
        .child(section.label())
        // GPUI routes pointer, Enter, and Space activation through on_click.
        // Keep one activation path so keyboard behavior follows native press/release semantics.
        .on_click(cx.listener(move |this, _, _, cx| {
            this.select_section(section, cx);
        }))
}

fn section_metrics(section: DesktopSection) -> [(&'static str, &'static str); 3] {
    match section {
        DesktopSection::Overview => [
            ("Revenue", "No financial data loaded"),
            ("Cash position", "No balances loaded"),
            ("Open work", "No project data loaded"),
        ],
        DesktopSection::Finance => [
            ("Cash position", "Read-only balance summary"),
            ("Receivables", "Invoices awaiting payment"),
            ("Payables", "Bills requiring attention"),
        ],
        DesktopSection::Customers => [
            ("Customers", "Customer portfolio"),
            ("Follow-ups", "Relationships to revisit"),
            ("Pipeline", "Open opportunities"),
        ],
        DesktopSection::Projects => [
            ("Active projects", "Work currently underway"),
            ("At risk", "Items needing intervention"),
            ("Completion", "Delivery progress"),
        ],
        DesktopSection::People => [
            ("Team members", "People in this workspace"),
            ("Time entries", "Time awaiting review"),
            ("Payroll", "Payroll status overview"),
        ],
        DesktopSection::Inventory => [
            ("Stock items", "Tracked inventory"),
            ("Low stock", "Items below reorder level"),
            ("Purchase orders", "Orders in progress"),
        ],
    }
}

fn section_attention_title(section: DesktopSection) -> &'static str {
    match section {
        DesktopSection::Overview => "Business attention",
        DesktopSection::Finance => "Financial priorities",
        DesktopSection::Customers => "Customer follow-through",
        DesktopSection::Projects => "Delivery watchlist",
        DesktopSection::People => "People operations",
        DesktopSection::Inventory => "Stock watchlist",
    }
}

fn section_attention_copy(section: DesktopSection) -> &'static str {
    match section {
        DesktopSection::Overview => "A consolidated list of important changes and decisions across your business.",
        DesktopSection::Finance => "Cash-flow signals, overdue receivables and upcoming obligations will be surfaced here.",
        DesktopSection::Customers => "Follow-ups, customer risks and relationship milestones will be organised here.",
        DesktopSection::Projects => "Milestones, blockers, owners and deadlines will be brought together here.",
        DesktopSection::People => "Approvals, time exceptions and people operations requiring attention will appear here.",
        DesktopSection::Inventory => "Reorder signals, stock exceptions and purchasing decisions will be highlighted here.",
    }
}

fn section_attention_rows(section: DesktopSection) -> [&'static str; 3] {
    match section {
        DesktopSection::Overview => ["Priorities across teams", "Upcoming commitments", "Recent business activity"],
        DesktopSection::Finance => ["Overdue customer invoices", "Bills due soon", "Unusual cash movement"],
        DesktopSection::Customers => ["Customers awaiting a response", "Renewals and key dates", "Accounts needing attention"],
        DesktopSection::Projects => ["Milestones due this week", "Blocked tasks", "Projects with schedule risk"],
        DesktopSection::People => ["Leave and time approvals", "Missing time entries", "Payroll readiness checks"],
        DesktopSection::Inventory => ["Items below reorder point", "Purchase orders awaiting receipt", "Stock movement exceptions"],
    }
}

fn attention_list(section: DesktopSection) -> impl IntoElement {
    div()
        .id("attention-items")
        .role(Role::List)
        .aria_label("Priority items")
        .flex()
        .flex_col()
        .children(section_attention_rows(section).into_iter().map(attention_row))
}

fn attention_row(label: &'static str) -> impl IntoElement {
    div()
        .id(label)
        .role(Role::ListItem)
        .flex()
        .flex_row()
        .items_center()
        .gap_3()
        .py_2()
        .child(div().size(px(6.0)).rounded_full().bg(rgb(BRAND_ACCENT)))
        .child(div().text_sm().text_color(rgb(LIGHT_TEXT_SECONDARY)).child(label))
}

fn section_heading(section: DesktopSection) -> &'static str {
    match section {
        DesktopSection::Overview => "Good morning.",
        DesktopSection::Finance => "Financial clarity.",
        DesktopSection::Customers => "Customer relationships.",
        DesktopSection::Projects => "Work in motion.",
        DesktopSection::People => "Your people, aligned.",
        DesktopSection::Inventory => "Know what is in stock.",
    }
}

fn section_description(section: DesktopSection) -> &'static str {
    match section {
        DesktopSection::Overview => "A clear view of the business, without the noise.",
        DesktopSection::Finance => "A finance workspace preview. No balances or transactions are connected.",
        DesktopSection::Customers => "A customer workspace preview. No customer records are connected.",
        DesktopSection::Projects => "A project workspace preview. No project records are connected.",
        DesktopSection::People => "A people workspace preview. No employee or payroll records are connected.",
        DesktopSection::Inventory => "An inventory workspace preview. No stock records are connected.",
    }
}

fn metric_card(label: &'static str, value: &'static str, detail: &'static str) -> impl IntoElement {
    div()
        .id(label)
        .role(Role::Group)
        .aria_label(label)
        .flex()
        .flex_col()
        .flex_1()
        .gap_3()
        .bg(rgb(LIGHT_SURFACE))
        .border_1()
        .border_color(rgb(LIGHT_BORDER))
        .rounded_lg()
        .p_4()
        .child(
            div()
                .text_xs()
                .text_color(rgb(LIGHT_TEXT_SECONDARY))
                .child(label),
        )
        .child(div().text_2xl().child(value))
        .child(
            div()
                .text_xs()
                .text_color(rgb(LIGHT_TEXT_MUTED))
                .child(detail),
        )
}

fn main() {
    application().run(|cx: &mut App| {
        cx.bind_keys([
            KeyBinding::new("tab", Tab, None),
            KeyBinding::new("shift-tab", TabPrev, None),
        ]);

        let bounds = Bounds::centered(None, size(px(1280.0), px(820.0)), cx);
        cx.open_window(
            WindowOptions {
                window_bounds: Some(WindowBounds::Windowed(bounds)),
                ..Default::default()
            },
            |window, cx| cx.new(|cx| AvenizeDesktop::new(window, cx)),
        )
        .expect("open Avenize desktop preview window");
        cx.activate(true);
    });
}


#[cfg(test)]
mod tests {
    use super::*;
    use gpui::TestApp;

    fn open_test_window() -> (TestApp, gpui::TestAppWindow<AvenizeDesktop>) {
        let mut app = TestApp::new();
        app.update(|cx| {
            cx.bind_keys([
                KeyBinding::new("tab", Tab, None),
                KeyBinding::new("shift-tab", TabPrev, None),
            ]);
        });

        let window = app.open_window(|window, cx| AvenizeDesktop::new(window, cx));
        (app, window)
    }

    #[test]
    fn tab_then_enter_activates_the_focused_destination() {
        let (mut app, mut window) = open_test_window();

        // The first Tab focuses Overview; the second focuses Finance.
        window.simulate_keystroke("tab");
        window.simulate_keystroke("tab");
        window.simulate_keystroke("enter");

        assert_eq!(
            window.read(|view, _| view.selected_section),
            DesktopSection::Finance
        );

        drop(window);
        app.update(|cx| cx.shutdown());
    }

    #[test]
    fn tab_then_space_activates_the_focused_destination() {
        let (mut app, mut window) = open_test_window();

        // Space is simulated separately because it is a named key, not text input.
        window.simulate_keystroke("tab");
        window.simulate_keystroke("tab");
        window.simulate_keystroke("space");

        assert_eq!(
            window.read(|view, _| view.selected_section),
            DesktopSection::Finance
        );

        drop(window);
        app.update(|cx| cx.shutdown());
    }
}
