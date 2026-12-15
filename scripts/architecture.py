"""Generate the four static code diagrams from the repository root.

Python 3.12 with Matplotlib. These are design drawings, not measured traces.
"""
from pathlib import Path

import matplotlib as mpl
mpl.use("Agg")
import matplotlib.pyplot as plt
from matplotlib.patches import FancyArrowPatch, FancyBboxPatch

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "results" / "figures"
OUT.mkdir(exist_ok=True, parents=True)
mpl.rcParams.update({"font.family": "DejaVu Sans", "svg.hashsalt": "admm",
                     "pdf.fonttype": 42, "svg.fonttype": "path"})
NAVY, TEXT, HAIR = "#112B43", "#496079", "#CBD8E3"
BLUE, TEAL, RED, GOLD = "#235AB3", "#016962", "#AB4437", "#955607"
FILL = {BLUE: "#EAF1FC", TEAL: "#E6F4F1", GOLD: "#FDF3DB",
        RED: "#F9EAE7", NAVY: "#F3F6FA"}


class Drawing:
    def __init__(self, title, note):
        self.fig = plt.figure(figsize=(12, 6.8))
        self.ax = self.fig.add_axes([0, 0, 1, 1], xlim=(0, 1200), ylim=(680, 0))
        self.ax.axis("off")
        self.text(45, 48, title, 18, NAVY, "bold", "left")
        self.text(46, 87, note, 11, TEXT, ha="left")
        self.line([(45, 116), (1155, 116)], HAIR)

    def text(self, x, y, label, size=11, color=NAVY, weight="normal", ha="center"):
        self.ax.text(x, y, label, ha=ha, va="center", fontsize=size,
                     color=color, weight=weight, linespacing=1.35, zorder=5)

    def line(self, points, color=TEXT, arrow=False, dotted=False):
        x, y = zip(*points)
        self.ax.plot(x, y, color=color, lw=1.3, ls="--" if dotted else "-", zorder=1)
        if arrow:
            self.ax.add_patch(FancyArrowPatch(points[-2], points[-1],
                              color=color, arrowstyle="-|>", mutation_scale=14,
                              lw=0, shrinkA=0, shrinkB=0, zorder=2))

    def link(self, *points, color=TEXT):
        self.line(points, color, arrow=True)

    def box(self, x, y, w, h, color, title, body="", solid=False):
        self.ax.add_patch(FancyBboxPatch((x-w/2, y-h/2), w, h,
                          boxstyle="round,pad=0,rounding_size=9", lw=1.1,
                          ec=color, fc=color if solid else FILL[color], zorder=3))
        self.text(x, y-16 if body else y, title, 12, "white" if solid else color, "bold")
        if body:
            self.text(x, y+16, body, 10.4, "white" if solid else NAVY)

    def label(self, x, y, s, color=TEXT):
        self.text(x, y, s, 10, color, "bold")

    def save(self, name):
        self.fig.canvas.draw()
        renderer = self.fig.canvas.get_renderer()
        boxes = []
        for t in self.ax.texts:
            bb = t.get_window_extent(renderer)
            if not self.fig.bbox.fully_contains(*bb.min) or not self.fig.bbox.fully_contains(*bb.max):
                raise ValueError(f"Off-canvas label {t.get_text()}")
            for old, other in boxes:
                if bb.overlaps(old):
                    raise ValueError(f"Label collision {other} / {t.get_text()}")
            boxes.append((bb, t.get_text()))
        for ext, metadata in (("png", {}), ("svg", {"Date": None}),
                              ("pdf", {"CreationDate": None})):
            self.fig.savefig(OUT / f"arch-{name}.{ext}", dpi=300, metadata=metadata)
        plt.close(self.fig)


def overview():
    d = Drawing("From a resource model to an allocation",
                "The same MoonBit engine drives local examples, browser sessions and controlled trials.")
    for x, label in ((198, "INPUT"), (600, "MOONBIT"), (1001, "OBSERVATION")):
        d.label(x, 151, label)
    for y, title, body in ((228, "Scenario", "Power, CPU or bandwidth"),
                           (354, "Channel & policy", "Seed, delay, loss, trigger"),
                           (480, "Operator actions", "Cuts, reports, restoration")):
        d.box(198, y, 302, 90, BLUE, title, body)
        d.link((349, y), (433, y), color=BLUE)
    d.box(600, 354, 334, 342, NAVY, "", solid=True)
    d.text(600, 224, "Engine", 15, "white", "bold")
    for i, s in enumerate(("Sense link quality", "Choose active components",
                           "Solve local prices", "Exchange edge messages",
                           "Measure residuals")):
        d.text(464, 278+i*47, str(i+1).zfill(2), 10, "#85E0D1", "bold", "left")
        d.text(510, 278+i*47, s, 11.5, "white", ha="left")
    for y, title, body in ((228, "Command line", "MoonBit examples  /  JSONL"),
                           (354, "Vue workbench", "JS bridge  /  paired frames"),
                           (480, "Benchmark runner", "Node timers  /  Python plots")):
        d.box(1001, y, 308, 90, TEAL, title, body)
        d.link((767, y), (847, y), color=TEAL)
    d.box(412, 602, 730, 86, GOLD, "Independent price bisection",
          "Uses the same model input. Only observers receive the reference result.")
    d.link((777, 602), (806, 602), (806, 504), (847, 504), color=GOLD)
    d.link((806, 504), (806, 378), (847, 378), color=GOLD)
    d.text(1001, 603, "Gap and feasibility\nreported separately", 11, GOLD)
    return d


def modules():
    d = Drawing("How Engine.step uses the core files",
                "Arrows trace the tick in execution order. The solver reads local coefficients and incident edge state.")
    for x, title, body, color in (
            (202, "channel.mbt", "Advance directional wires", BLUE),
            (600, "control.mbt", "Detect timeouts and select mode", BLUE),
            (998, "graph.mbt", "Label connected components", BLUE)):
        d.box(x, 205, 308, 94, color, title, body)
    d.link((356, 205), (446, 205))
    d.link((754, 205), (844, 205))
    d.link((998, 252), (998, 300), (600, 300), (600, 342))
    d.label(789, 280, "active links")
    d.box(202, 389, 308, 94, NAVY, "model.mbt", "Costs, boxes and local shares")
    d.link((356, 389), (446, 389))
    d.box(600, 389, 308, 94, TEAL, "consensus.mbt", "Solve each node subproblem")
    d.link((754, 389), (844, 389))
    d.box(998, 389, 308, 94, TEAL, "transport.mbt", "Gate, buffer and verify packets")
    d.link((998, 436), (998, 508))
    d.box(998, 555, 308, 94, TEAL, "consensus.mbt", "Update pairs and residuals")
    d.link((844, 555), (754, 555))
    d.box(600, 555, 308, 94, NAVY, "engine.mbt", "Evaluate stop criteria")
    d.link((446, 555), (356, 555))
    d.box(202, 555, 308, 94, GOLD, "Engine.frame()", "Snapshot on request")
    d.text(600, 642, "The separate verification package imports the root library. No reverse import exists.", 11, TEXT)
    return d


def sequence():
    d = Drawing("When an edge can update",
                "Illustrative two-tick exchange. This example assumes a one-tick delay from the right endpoint.")
    for x, title, color in ((175, "Node i", NAVY), (450, "Mailbox i", BLUE),
                            (750, "Mailbox j", BLUE), (1025, "Node j", NAVY)):
        d.box(x, 172, 220, 56, color, title)
        d.line([(x, 200), (x, 613)], HAIR, dotted=True)
    d.label(69, 264, "k", BLUE)
    d.label(69, 432, "k + 1", BLUE)
    d.link((175, 265), (450, 265), color=BLUE)
    d.text(312, 241, "price i arrives", 10.5)
    d.link((1025, 265), (750, 432), color=BLUE)
    d.text(984, 347, "price j\nin flight", 10.5)
    d.box(600, 320, 386, 62, GOLD, "Hold z and u")
    d.text(600, 374, "Only i has a fresh sample", 10.5, GOLD)
    d.text(312, 405, "event gate stays closed", 10.5)
    d.line([(175, 432), (348, 432)], TEXT, dotted=True)
    d.text(350, 432, "×", 14, RED, "bold")
    d.link((450, 432), (450, 485), color=TEAL)
    d.link((750, 432), (750, 485), color=TEAL)
    d.box(600, 530, 562, 90, TEAL, "Commit once and clear both fresh flags",
          "Use price i from k and price j from k + 1 delivery")
    d.link((319, 530), (175, 530), color=TEAL)
    d.link((881, 530), (1025, 530), color=TEAL)
    d.text(600, 628, "Both nodes read the updated edge on their next local solve. Expired samples cannot commit.", 11, TEXT)
    return d


def modes():
    d = Drawing("Adaptive coordination",
                "Q is the mean link quality. L and H are the low and high thresholds. Normal transitions observe dwell time.")
    boxes = [(193, "Global", "All reachable links", BLUE),
             (600, "Local", "Filter links below L / 2", TEAL),
             (1007, "Autonomous", "Project each local share", GOLD)]
    for x, title, note, color in boxes:
        d.box(x, 335, 286, 102, color, title, note)
    d.link((193, 284), (193, 214), (600, 214), (600, 284), color=TEAL)
    d.label(396, 185, "Partition or Q < L", TEAL)
    d.link((645, 284), (645, 214), (1007, 214), (1007, 284), color=GOLD)
    d.label(826, 185, "Severe loss or isolation", GOLD)
    d.link((550, 386), (550, 453), (193, 453), (193, 386), color=BLUE)
    d.label(371, 477, "Connected and Q ≥ H", BLUE)
    d.link((1007, 386), (1007, 453), (645, 453), (645, 386), color=TEAL)
    d.label(826, 477, "Q ≥ L, global test fails", TEAL)
    d.line([(48, 520), (1152, 520)], HAIR)
    d.text(50, 556, "Direct transitions", 11.5, NAVY, "bold", "left")
    d.text(50, 591, "Global to Autonomous", 11, GOLD, "bold", "left")
    d.text(345, 591, "No live edge, or severe loss under the safety and dwell rules.", 11, TEXT, ha="left")
    d.text(50, 626, "Autonomous to Global", 11, BLUE, "bold", "left")
    d.text(345, 626, "Connected and Q ≥ H after dwell. See the ordered tests for exceptions.", 11, TEXT, ha="left")
    return d


if __name__ == "__main__":
    for draw in (overview, modules, sequence, modes):
        draw().save(draw.__name__)

