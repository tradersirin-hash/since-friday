// The button in the note of the online demo.
const $ = (id) => document.getElementById(id);

$("online-again").addEventListener("click", async () => {
  $("busy-text").textContent = "Going back to Friday 11 December";
  $("busy").hidden = false;
  try {
    const answer = await fetch("api/v1/reset", { method: "POST", headers: { "Content-Type": "application/json" }, body: "{}" });
    if (!answer.ok) throw new Error((await answer.json()).message);
    location.reload();
  } catch (error) {
    $("busy").hidden = true;
    $("problem").textContent = error.message;
    $("problem").hidden = false;
  }
});
