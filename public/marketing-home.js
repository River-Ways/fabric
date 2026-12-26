(function () {
  const data = {
    customer: [
      "Every relationship has a next step.",
      "Keep customer context connected to the work, ownership and outcome that follow.",
    ],
    work: [
      "Projects reveal their dependencies.",
      "Connect milestones, blockers and owners without losing the customer context.",
    ],
    people: [
      "Accountability travels with the work.",
      "Make clear who owns an action, who can approve it and what happens next.",
    ],
    money: [
      "Financial impact stays connected.",
      "Relate invoices and commitments to the work and decisions behind them.",
    ],
  };
  const buttons = [...document.querySelectorAll(".relationship-node")];
  buttons.forEach((button) =>
    button.addEventListener("click", () => {
      const key = button.dataset.topic;
      buttons.forEach((item) => {
        const selected = item === button;
        item.classList.toggle("is-selected", selected);
        item.setAttribute("aria-pressed", String(selected));
      });
      document.getElementById("insight-title").textContent = data[key][0];
      document.getElementById("insight-copy").textContent = data[key][1];
    })
  );
})();
