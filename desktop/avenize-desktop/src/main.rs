#![forbid(unsafe_code)]

//! Early visual shell only. This prototype uses illustrative, non-live values.
//! It deliberately has no authentication, network access, or write actions.

use gpui::{
    App, Bounds, Context, Render, SharedString, Window, WindowBounds, WindowOptions, div,
    prelude::*, px, rgb, size,
};
use gpui_platform::application;

struct AvenizeDesktop {
    workspace_name: SharedString,
}

impl Render for AvenizeDesktop {
    fn render(&mut self, _window: &mut Window, _cx: &mut Context<Self>) -> impl IntoElement {
        div()
            .flex()
            .flex_row()
            .size_full()
            .bg(rgb(0x101512))
            .text_color(rgb(0xF1F5F1))
            .child(
                div()
                    .flex()
                    .flex_col()
                    .flex_shrink_0()
                    .w(px(244.0))
                    .gap_3()
                    .p_5()
                    .bg(rgb(0x171F1A))
                    .child(
                        div()
                            .text_xl()
                            .text_color(rgb(0xD7FB69))
                            .child("AVENIZE"),
                    )
                    .child(
                        div()
                            .text_sm()
                            .text_color(rgb(0x9AA79E))
                            .child("BUSINESS OS"),
                    )
                    .child(
                        div()
                            .mt_6()
                            .text_sm()
                            .text_color(rgb(0xD7FB69))
                            .child("WORKSPACE"),
                    )
                    .child(sidebar_item("Overview", true))
                    .child(sidebar_item("Finance", false))
                    .child(sidebar_item("Customers", false))
                    .child(sidebar_item("Projects", false))
                    .child(sidebar_item("People", false))
                    .child(sidebar_item("Inventory", false))
                    .child(
                        div()
                            .mt_6()
                            .text_xs()
                            .text_color(rgb(0x7F8D83))
                            .child("NATIVE DESKTOP PREVIEW"),
                    ),
            )
            .child(
                div()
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
                                            .text_color(rgb(0x9AA79E))
                                            .child(format!("{}  /  Overview", self.workspace_name)),
                                    )
                                    .child(div().text_2xl().child("Good morning.")),
                            )
                            .child(
                                div()
                                    .bg(rgb(0x253229))
                                    .rounded_lg()
                                    .p_3()
                                    .text_sm()
                                    .text_color(rgb(0xD7FB69))
                                    .child("PREVIEW · NOT CONNECTED"),
                            ),
                    )
                    .child(
                        div()
                            .text_sm()
                            .text_color(rgb(0x9AA79E))
                            .child("A clear view of the business, without the noise."),
                    )
                    .child(
                        div()
                            .flex()
                            .flex_row()
                            .gap_3()
                            .child(metric_card("REVENUE", "—", "Connect a read-only data source"))
                            .child(metric_card("CASH POSITION", "—", "No financial data loaded"))
                            .child(metric_card("OPEN WORK", "—", "No project data loaded")),
                    )
                    .child(
                        div()
                            .flex()
                            .flex_col()
                            .gap_3()
                            .bg(rgb(0x19221C))
                            .rounded_lg()
                            .p_5()
                            .child(div().text_lg().child("Business attention"))
                            .child(
                                div()
                                    .text_sm()
                                    .text_color(rgb(0x9AA79E))
                                    .child("Your priorities and recommendations will appear here after a secure, read-only connection is implemented."),
                            ),
                    )
                    .child(
                        div()
                            .text_xs()
                            .text_color(rgb(0x748178))
                            .child("Illustrative interface · No live business records · No write operations"),
                    ),
            )
    }
}

fn sidebar_item(label: &'static str, selected: bool) -> impl IntoElement {
    let background = if selected { 0x29372B } else { 0x171F1A };
    let foreground = if selected { 0xD7FB69 } else { 0xB6C0B8 };

    div()
        .bg(rgb(background))
        .rounded_md()
        .p_3()
        .text_sm()
        .text_color(rgb(foreground))
        .child(label)
}

fn metric_card(label: &'static str, value: &'static str, detail: &'static str) -> impl IntoElement {
    div()
        .flex()
        .flex_col()
        .flex_1()
        .gap_3()
        .bg(rgb(0x19221C))
        .rounded_lg()
        .p_4()
        .child(
            div()
                .text_xs()
                .text_color(rgb(0x9AA79E))
                .child(label),
        )
        .child(div().text_2xl().child(value))
        .child(
            div()
                .text_xs()
                .text_color(rgb(0x748178))
                .child(detail),
        )
}

fn main() {
    application().run(|cx: &mut App| {
        let bounds = Bounds::centered(None, size(px(1280.0), px(820.0)), cx);
        cx.open_window(
            WindowOptions {
                window_bounds: Some(WindowBounds::Windowed(bounds)),
                ..Default::default()
            },
            |_, cx| {
                cx.new(|_| AvenizeDesktop {
                    workspace_name: "Your business".into(),
                })
            },
        )
        .expect("open Avenize desktop preview window");
        cx.activate(true);
    });
}
