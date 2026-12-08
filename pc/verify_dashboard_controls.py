"""Exercise the desktop dashboard through real Qt mouse and keyboard events."""
from pathlib import Path
import csv
import json
import os
import tempfile
import time
os.environ['QT_QPA_PLATFORM'] = 'offscreen'
os.environ['MPLBACKEND'] = 'QtAgg'
from PySide6.QtCore import QPoint, Qt, QTimer
from PySide6.QtTest import QTest
from PySide6.QtWidgets import QApplication, QFileDialog
from PIL import Image

import dashboard as d

QApplication.setAttribute(Qt.ApplicationAttribute.AA_DontUseNativeDialogs)
qt = QApplication([])
app = d.Dashboard(d.Config(seconds=30))
canvas = app.fig.canvas
canvas.manager.show()
qt.processEvents()
canvas.draw()

def click(name):
    click_axes(app.buttons[name].ax)

def click_axes(axes):
    bounds = axes.bbox
    ratio = canvas.device_pixel_ratio
    p = QPoint(round((bounds.x0 + bounds.width / 2) / ratio),
               round(canvas.height() - (bounds.y0 + bounds.height / 2) / ratio))
    QTest.mouseClick(canvas, Qt.MouseButton.LeftButton, pos=p)
    qt.processEvents()

def until(test):
    deadline = time.monotonic() + 8
    while not test() and time.monotonic() < deadline:
        qt.processEvents()
        QTest.qWait(25)
    assert test(), app.session.phase

try:
    canvas.manager.resize(1200, 780)
    qt.processEvents()
    click("port_menu")
    click_axes(app._menus["port"][1].ax)
    assert app.inputs["port"].text == "RISC-V simulator"
    click("port_menu")
    click_axes(app._menus["port"][0].ax)
    assert app.inputs["port"].text == "Board simulator"
    click("speed_menu")
    QTest.keyClick(canvas, Qt.Key.Key_Escape)
    assert app._open_menu is None
    for preset in ["real", "sweep", "synthetic"]:
        click(preset)
        assert app.inputs["source"].text == preset
        assert app.buttons[preset].label.get_text().startswith("✓")
    click("art")
    assert app.art_layers and all(not a.get_visible() for a in app.art_layers)
    click("art")
    assert all(a.get_visible() for a in app.art_layers)
    click("start")
    until(lambda: app.session.sent > 0)
    click("pause")
    assert app.session.phase == "Paused" and "Resume" in app.buttons["pause"].label.get_text()
    QTest.qWait(140)
    app.tick()
    paused_count = app.session.sent
    QTest.qWait(180)
    app.tick()
    assert app.session.sent == paused_count
    click("pause")
    until(lambda: app.session.sent > paused_count)
    QTest.keyClick(canvas, Qt.Key.Key_Space)
    assert app.session.phase == "Paused"
    QTest.keyClick(canvas, Qt.Key.Key_Space)
    assert app.session.phase == "Streaming"
    click("stop")
    until(lambda: app.session.phase == "Stopped")
    assert 0 < app.session.sent < 7500
    click("start")
    until(lambda: app.session.sent > 0)
    QTest.keyClick(canvas, Qt.Key.Key_Escape)
    until(lambda: app.session.phase == "Stopped")

    datafile = d.HERE / "data" / "ecg_synthetic_sweep_55_to_110bpm_60s.csv"
    def choose_file():
        dialog = qt.activeModalWidget()
        if isinstance(dialog, QFileDialog):
            dialog.selectFile(str(datafile))
            dialog.accept()
    QTimer.singleShot(250, choose_file)
    QTimer.singleShot(4500, lambda: qt.activeModalWidget().reject() if qt.activeModalWidget() else None)
    click("browse")
    assert Path(app.inputs["source"].text) == datafile, app.notice.get_text()
    app.inputs["seconds"].set_val("12")
    click("speed_menu")
    click_axes(app._menus["speed"][2].ax)
    assert app.inputs["speed"].text == "Fastest"
    click("start")
    until(lambda: app.session.phase == "Complete")
    assert app.session.sent == app.session.summary["n"] == 3000
    assert app.session.bpm > 0 and app.session.beats and app.session.mismatch_total == 0
    assert app.bpm_text.get_text() == str(app.session.bpm) and app.cycle_bars_ax.get_visible()
    assert any(y > 0 for y in app.filt_line.get_ydata())
    assert any(y > 0 for y in app.integ_line.get_ydata())
    assert len(app.trend_line.get_ydata()) > 0
    with tempfile.TemporaryDirectory() as tmp:
        prefix = Path(tmp) / "button_export"
        app.output_prefix = lambda: prefix
        click("png")
        with Image.open(prefix.with_suffix(".png")) as picture:
            assert picture.width > 1000 and picture.height > 500
            picture.verify()
        click("csv")
        with prefix.with_suffix(".csv").open(newline="") as stream:
            assert len(list(csv.DictReader(stream))) == 3000
        summary = json.loads(prefix.with_suffix(".json").read_text())
        assert summary["samples"] == 3000 and summary["bpm"] == app.session.bpm
    print("PASS: 10 action buttons, both selectors, Space/Escape, CSV picker, PNG/CSV/JSON exports, charts and readouts.")
finally:
    app.close()
    app.plt.close(app.fig)
