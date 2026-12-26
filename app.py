
import streamlit as st
import pandas as pd
import plotly.express as px

st.set_page_config(
    page_title="Zippto Night Owl Dashboard",
    page_icon="🌙",
    layout="wide"
)

@st.cache_data
def load_data():
    orders = pd.read_csv("delivered_orders_clean.csv.gz")
    stores = pd.read_csv("stores.csv")
    costs = pd.read_csv("cost_rider_by_hour.csv")
    refunds = pd.read_csv("refund_orders_clean.csv")
    return orders, stores, costs, refunds

orders, stores, costs, refunds = load_data()

orders["created_at_ist"] = pd.to_datetime(
    orders["created_at_ist"], errors="coerce"
)

orders["Hour"] = orders["created_at_ist"].dt.hour
orders["Day Type"] = orders["Hour"].apply(
    lambda x: "Night" if x < 4 else "Day"
)

orders["Net GMV"] = (
    orders["gmv"].fillna(0) -
    orders["discount"].fillna(0)
)

orders["On Time"] = (
    orders["delivered_minutes"] <=
    orders["promised_minutes"]
)

launch = pd.Timestamp("2026-09-28", tz="Asia/Kolkata")
end_date = orders["created_at_ist"].max().date()
days = (end_date - launch.date()).days + 1

data = orders[
    orders["created_at_ist"] >= launch
].copy()

data = data.merge(
    costs,
    left_on="Hour",
    right_on="hour",
    how="left"
)

data["Contribution"] = (
    0.22 * data["Net GMV"]
    + data["delivery_fee"].fillna(0)
    - data["rider_cost_per_order"].fillna(0)
    - 7
)

stores["Enabled"] = (
    stores["night_enabled"].astype(str)
    .str.lower().isin(["true", "1", "1.0"])
)

st.title("🌙 ZIPPTO | NIGHT OWL PERFORMANCE DASHBOARD")
st.caption("Business performance • Unit economics • Customer behaviour")

st.sidebar.header("Dashboard Filters")

cities = sorted(data["city_clean"].dropna().unique())

selected_cities = st.sidebar.multiselect(
    "Select City", cities, default=cities
)

selected_types = st.sidebar.multiselect(
    "Select Day Type",
    ["Day", "Night"],
    default=["Day", "Night"]
)

filtered = data[
    data["city_clean"].isin(selected_cities)
    & data["Day Type"].isin(selected_types)
].copy()

night = filtered[filtered["Day Type"] == "Night"]

all_city_orders = orders[
    orders["city_clean"].isin(selected_cities)
    & orders["Day Type"].isin(selected_types)
]

fixed_cost = (
    stores[
        stores["Enabled"]
        & stores["city"].isin(selected_cities)
    ].shape[0] * 2300 * days
)

def pct(a, b):
    return 100 * a / b if b else 0

repeat_counts = night.groupby("customer_id").size()

k1, k2, k3 = st.columns(3)

k1.metric("Total Delivered Orders", f"{len(all_city_orders):,}")
k2.metric("Total GMV", f"₹{all_city_orders['gmv'].sum()/1e6:.2f}M")
k3.metric("Avg Delivery Time", f"{all_city_orders['delivered_minutes'].mean():.2f} min")

k4, k5, k6 = st.columns(3)

k4.metric("Night Order Share", f"{pct(len(night), len(filtered)):.2f}%")
k5.metric("Night Repeat Rate", f"{pct((repeat_counts >= 2).sum(), len(repeat_counts)):.2f}%")
k6.metric("Experiment Lift (Overall)", "+14.85%")

st.divider()

def bar(frame, x, y, title):
    fig = px.bar(
        frame, x=x, y=y,
        title=title,
        text_auto=".2f",
        color_discrete_sequence=["#3159A5"]
    )
    fig.update_layout(
        height=340,
        margin=dict(l=15, r=15, t=55, b=15)
    )
    st.plotly_chart(fig, use_container_width=True)

summary = filtered.groupby("Day Type").agg(
    AOV=("gmv", "mean"),
    On_Time=("On Time", "mean"),
    Contribution=("Contribution", "sum"),
    Orders=("order_id", "count"),
    GMV=("gmv", "sum")
).reset_index()

summary["On Time %"] = summary["On_Time"] * 100

summary.loc[
    summary["Day Type"] == "Night",
    "Contribution"
] -= fixed_cost

summary["Contribution per Order"] = (
    summary["Contribution"] / summary["Orders"]
)

c1, c2 = st.columns(2)

with c1:
    bar(summary, "Day Type", "AOV",
        "Average Order Value (₹)")

with c2:
    bar(summary, "Day Type", "Contribution per Order",
        "Contribution per Order (₹)")

c3, c4 = st.columns(2)

with c3:
    bar(summary, "Day Type", "On Time %",
        "On-Time Delivery (%)")


with c4:
    city_view = filtered.copy()

    refund_map = refunds.groupby(
        "original_order_id"
    )["gmv"].apply(lambda x: x.abs().sum())

    city_view["Net GMV"] = (
        city_view["gmv"]
        - city_view["order_id"].map(refund_map).fillna(0)
    )

    revenue = city_view.groupby(
        "city_clean"
    )["Net GMV"].sum().reset_index()

    bar(revenue, "city_clean", "Net GMV",
        "Net GMV by City (₹)")


c5, c6 = st.columns(2)


with c5:
    if night.empty:
        st.subheader("City-wise Night Contribution (₹)")
        st.info("No night orders in the selected filters.")
    else:
        city_margin = night.groupby("city_clean").agg(
            Margin=("Contribution", "sum"),
            Orders=("order_id", "count")
        ).reset_index()

        city_cost = (
            stores[stores["Enabled"]]
            .groupby("city").size() * 2300 * days
        )

        city_margin["Fixed Cost"] = (
            city_margin["city_clean"]
            .map(city_cost).fillna(0).astype(float)
        )

        city_margin["Contribution per Order"] = (
            (city_margin["Margin"].astype(float)
             - city_margin["Fixed Cost"])
            / city_margin["Orders"]
        )

        bar(city_margin, "city_clean",
            "Contribution per Order",
            "City-wise Night Contribution (₹)")


   

with c6:
    delivery = filtered.groupby(
        "city_clean"
    )["delivered_minutes"].mean().reset_index()

    bar(delivery, "city_clean", "delivered_minutes",
        "Average Delivery Time (Min)")

c7, c8 = st.columns(2)

with c7:
    refund_data = refunds.copy()
    refund_data["Refund GMV"] = refund_data["gmv"].abs()

    refund_totals = refund_data.groupby(
        "original_order_id"
    )["Refund GMV"].sum()

    refund_view = filtered.copy()

    refund_view["Refund GMV"] = (
        refund_view["order_id"]
        .map(refund_totals).fillna(0)
    )

    refund_summary = refund_view.groupby(
        "Day Type"
    )[["Refund GMV", "gmv"]].sum().reset_index()

    refund_summary["Refund Rate %"] = (
        100 * refund_summary["Refund GMV"]
        / refund_summary["gmv"]
    )

    bar(refund_summary, "Day Type", "Refund Rate %",
        "Refund Rate (%)")

with c8:
    experiment = pd.DataFrame({
        "Group": ["control", "free_delivery"],
        "Average Night Orders": [0.65, 0.75]
    })

    bar(experiment, "Group", "Average Night Orders",
        "Free Delivery Experiment (Overall)")

    st.caption("Rounded aggregate results; not affected by filters.")

st.divider()

st.subheader("Business Insights")

st.markdown("""
- Night delivery shows strong customer loyalty.
- Night operations require profitability improvements.
- Bengaluru is closest to night-time break-even.
- Free delivery increases night order frequency.
- Expansion should prioritize sustainable unit economics.
""")

st.caption(
    "Night hours: 00:00–03:59 IST | Launch: 28 September 2026"
)
