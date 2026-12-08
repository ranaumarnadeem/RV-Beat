"""White-and-green RV-Beat layout shared by the live window and PNG exports."""
import math

from matplotlib import ticker
from matplotlib.lines import Line2D
from matplotlib.patches import FancyBboxPatch, Rectangle
from matplotlib.transforms import Affine2D
from matplotlib.widgets import Button, TextBox


W, H = 1512, 990
PORT_CHOICES = {'Board simulator': 'fake', 'RISC-V simulator': 'iss'}
SPEED_CHOICES = {'Live (1×)': 1, 'Fast (4×)': 4, 'Fastest': 0}
C = dict(page='#f2f4ef', panel='#fcfdf9', edge='#d2ded5', ink='#172f30',
         sub='#4c655c', button_hover='#e3ece4', selected='#d1e7d8',
         selected_hover='#c0ddcb', green='#176754', scope='#112c30',
         grid='#345155', pale='#eaf2e7', raw='#b9cfdc', filt='#55e7ca',
         integ='#cfbdfb', beat='#ff967e', bad='#a33632', warn='#8d601c')


def rect(x, y, w, h):
    """Top-left design coordinates to Matplotlib figure fractions."""
    return [x / W, 1 - (y + h) / H, w / W, h / H]


class DashboardView:
    def build_view(self, artwork, presets, fs, window):
        fig = self.fig
        self._coords = Affine2D().scale(1 / W, -1 / H).translate(0, 1) + fig.transFigure

        def box(x, y, w, h, fill, edge='none', radius=12, z=-3):
            patch = FancyBboxPatch((x, y), w, h, transform=self._coords,
                boxstyle=f'round,pad=0,rounding_size={radius}', facecolor=fill,
                edgecolor=edge, linewidth=.8, zorder=z)
            fig.add_artist(patch)
            return patch

        def text(x, y, value, size=14, color=C['ink'], bold=False, align='left', **style):
            return fig.text(x / W, 1-y/H, value, fontsize=.72*size, va='center',
                ha=align, weight='bold' if bold else 'normal', color=color, **style)

        def line(x1, y1, x2, y2, color, width=1):
            fig.add_artist(Line2D([x1, x2], [y1, y2], transform=self._coords,
                                  color=color, lw=width, zorder=-1))

        def button(key, title, x, y, w, h, callback, primary=False):
            color = C['green'] if primary else C['panel']
            ax = fig.add_axes(rect(x, y, w, h))
            widget = Button(ax, title, color=color,
                            hovercolor='#215c49' if primary else C['button_hover'])
            # Clip the button's native hover surface to its rounded outline.
            outline = box(x, y, w, h, color, C['green'] if primary else '#b9cbbf', 7)
            ax.patch.set_clip_path(outline)
            ax.patch.set_linewidth(0)
            for spine in ax.spines.values():
                spine.set_visible(False)
            widget.label.set(color='white' if primary else C['ink'], fontsize=10, weight='medium')
            widget.on_clicked(callback)
            widget.set_active(self.interactive)
            self.buttons[key] = widget
            return widget

        self._menus = {}
        self._open_menu = None
        def field(key, label, value, x, w, choices=None):
            text(x, 168, label, 13, C['sub'], True)
            ax = fig.add_axes(rect(x+1, 183, w-35 if choices else w-2, 32))
            widget = TextBox(ax, '', initial=value, color='#ffffff', hovercolor='#eff5ef')
            outline = box(x, 182, w, 34, '#ffffff', '#c4d2c8', 5)
            ax.patch.set_clip_path(outline)
            for spine in ax.spines.values():
                spine.set_visible(False)
            widget.text_disp.set(color=C['ink'], fontsize=10.2, clip_on=True)
            widget.text_disp.set_clip_path(ax.patch)
            widget.cursor.set_color(C['green'])
            widget.set_active(self.interactive)
            self.inputs[key] = widget
            if choices:
                button(key+'_menu', '▾', x+w-32, 182, 32, 34, lambda _: self.show_menu(key))
                options = []
                for i, title in enumerate(choices):
                    opt_ax = fig.add_axes(rect(x, 219 + i*32, w, 32), zorder=12)
                    option = Button(opt_ax, title, color=C['panel'], hovercolor=C['selected'])
                    option.label.set(color=C['ink'], fontsize=10)
                    for spine in opt_ax.spines.values():
                        spine.set_color('#aabfb0')
                    option.on_clicked(lambda _, selected=title: self.choose_option(key, selected))
                    opt_ax.set_visible(False)
                    option.set_active(False)
                    options.append(option)
                self._menus[key] = options

        box(0, 0, W, 65, C['panel'], radius=0)
        line(0, 64, W, 64, C['edge'])
        box(28, 12, 41, 41, '#123f3c', radius=10)
        fig.add_artist(Line2D([34,41,45,49,54,58,63], [35,35,29,42,21,35,35],
            transform=self._coords, color='#a5f3c9', lw=1.7))
        text(82, 32, 'RV-Beat', 29, bold=True)
        line(223, 20, 223, 45, C['edge'])
        text(245, 33, 'RISC-V / FPGA heartbeat monitor', 16, C['sub'])
        text(1484, 25, 'Shahzaib Ahmed', 16, bold=True, align='right')
        text(1484, 46, 'GROUP 3   /   S19', 12, C['sub'], align='right', family='monospace')

        text(28, 109, 'Signal monitor', 35, bold=True)
        button('png', 'Save PNG', 769, 90, 99, 38, self.save_png)
        button('csv', 'Export data', 878, 90, 116, 38, self.export)
        line(1012, 98, 1012, 121, '#c4d1c7')
        button('start', 'Start / Restart', 1030, 90, 146, 38, self.start, primary=True)
        button('pause', 'Pause  [Space]', 1186, 90, 158, 38, self.pause)
        button('stop', 'Stop  [Esc]', 1354, 90, 130, 38, self.request_stop)

        box(28, 147, 1456, 84, C['panel'], C['edge'])
        port = next((label for label, value in PORT_CHOICES.items() if value == self.config.port), self.config.port)
        speed = next((label for label, value in SPEED_CHOICES.items() if value == self.config.speed), f'{self.config.speed:g}')
        field('port', 'Board / port', port, 47, 251, PORT_CHOICES)
        field('source', 'Recording / CSV path', self.config.source, 317, 207)
        button('browse', 'Browse CSV', 530, 182, 109, 34, self.browse)
        text(658, 168, 'Recording preset', 13, C['sub'], True)
        for index, (key, label) in enumerate(presets.items()):
            button(key, label, 658+index*96, 182, 93, 34, lambda event, source=key: self.select_source(source))
        field('seconds', 'Duration (seconds)', f'{self.config.seconds:g}', 965, 175)
        field('speed', 'Playback speed', speed, 1159, 306, SPEED_CHOICES)
        fig.canvas.mpl_connect('button_press_event', self.dismiss_outside_menu)
        self.inputs['source'].on_text_change(self.update_preset_colours)
        self.update_preset_colours(self.config.source)

        box(28, 246, 1018, 470, C['scope'], radius=16)
        text(51, 282, 'Signal traces', 25, '#f3faf5', True)
        text(1024, 282, f'{fs} Hz   ·   Last 4 s', 14, '#bed8d3', align='right', family='monospace')
        for x, label, color, style in [(52,'Raw ECG',C['raw'],'-'), (166,'FIR-filtered ECG',C['filt'],'-'),
                                        (341,'Detected beat',C['beat'],'--')]:
            fig.add_artist(Line2D([x,x+20],[320,320],transform=self._coords,color=color,lw=1.8,ls=style))
            text(x+28, 320, label, 14, '#e4efea')
        text(95, 349, 'ECG  /  mV', 15, '#d9e9e6')
        text(95, 532, 'Moving-window integrator  /  counts', 15, '#d9e9e6')
        self.ax_ecg = fig.add_axes(rect(96, 372, 904, 125))
        self.ax_integ = fig.add_axes(rect(96, 557, 904, 83), sharex=self.ax_ecg)
        for ax in (self.ax_ecg, self.ax_integ):
            self.style_plot(ax, dark=True)
        self.ax_ecg.set_xlim(0, window / fs)
        self.ax_ecg.tick_params(labelbottom=False)
        self.ax_integ.xaxis.set_major_locator(ticker.MultipleLocator(1))
        self.ax_integ.xaxis.set_minor_locator(ticker.MultipleLocator(.2))
        self.ax_integ.xaxis.set_major_formatter(ticker.StrMethodFormatter('{x:.0f} s'))
        self.ax_integ.yaxis.set_major_formatter(ticker.EngFormatter(sep=''))
        self.ax_ecg.yaxis.set_major_locator(ticker.MaxNLocator(nbins=4,steps=[1,2,5,10]))
        self.ax_integ.yaxis.set_major_locator(ticker.MaxNLocator(nbins=3,steps=[1,2,5,10]))
        self.raw_line, = self.ax_ecg.plot([],[],color=C['raw'],lw=1.25)
        self.filt_line, = self.ax_ecg.plot([],[],color=C['filt'],lw=1.65)
        self.integ_line, = self.ax_integ.plot([],[],color=C['integ'],lw=1.5)
        self.integ_fill = self.ax_integ.fill_between([],[],0,color=C['integ'],alpha=.12,lw=0)
        self.ecg_markers, self.integ_markers = [
            ax.plot([],[],color=C['beat'],lw=.85,ls=(0,(3,4)),transform=ax.get_xaxis_transform())[0]
            for ax in (self.ax_ecg,self.ax_integ)]
        self.beat_points, = self.ax_ecg.plot([],[],color=C['beat'],marker='v',ms=4.3,ls='none',
                                               transform=self.ax_ecg.get_xaxis_transform())
        line(50, 673, 1024, 673, '#345154', .8)
        self.details = text(51, 693, '', 13, '#c6dcd7')
        text(1024, 693, 'UART  115,200 baud', 13, '#bcd2ce', align='right')

        box(1062, 246, 422, 470, C['pale'], C['edge'], 16)
        text(1082, 282, 'Heart rate', 23, bold=True)
        self.art_layers = []
        try:
            image = self.plt.imread(artwork)
        except (OSError, ValueError):
            image = None
        if image is not None:
            art = fig.add_axes(rect(1276, 301, 196, 249), zorder=-1)
            art.imshow(image)
            art.set_axis_off()
            self.art_layers.append(art)
        button('art', 'Heart art  ·  On' if self.art_layers else 'Art unavailable',
               1350, 266, 115, 29, self.toggle_art)
        self.bpm_text = text(1082, 371, '—', 81, '#18594f', True)
        self.bpm_unit = text(1210, 390, 'bpm', 19, '#32695b', True)
        text(1082, 442, 'Latest RR interval', 14, C['sub'])
        self.rr_text = text(1082, 472, '—', 24, bold=True)
        line(1082, 556, 1463, 556, '#c5d6c8')
        stats = []
        for i, (x, label) in enumerate([(1082,'Detected beats'), (1205,'Samples received'), (1350,'Mismatch flags')]):
            if i:
                line(x-10, 570, x-10, 622, '#c5d6c8')
            text(x, 580, label, 12.5, C['sub'])
            stats.append(text(x, 609, '0', 24, bold=True))
        self.beat_text, self.sample_text, self.mismatch_text = stats
        line(1082, 637, 1463, 637, '#c5d6c8')
        self.phase_text = text(1082, 658, 'Ready', 15, C['green'], True)
        self.time_text = text(1463, 658, '', 13, C['sub'], align='right')
        box(1082, 675, 381, 4, '#c5dbcd', radius=1)
        self.progress = Rectangle((1082,675),0,4,transform=self._coords,color='#419273',lw=0,zorder=-1)
        fig.add_artist(self.progress)
        text(1082, 695, 'Recording time', 13, C['sub'])
        self.percent_text = text(1463, 695, '0%', 13, C['sub'], align='right')

        box(28, 731, 1018, 220, C['panel'], C['edge'], 16)
        text(51, 765, 'Heart-rate trend', 23, bold=True)
        text(1024, 765, 'Full recording', 14, C['sub'], align='right')
        text(51, 792, 'Beats per minute', 13, C['sub'])
        self.ax_trend = fig.add_axes(rect(95, 813, 911, 99))
        self.style_plot(self.ax_trend, dark=False)
        self.ax_trend.xaxis.set_major_locator(ticker.MaxNLocator(nbins=6, min_n_ticks=2))
        self.ax_trend.xaxis.set_major_formatter(ticker.StrMethodFormatter('{x:g} s'))
        self.ax_trend.yaxis.set_major_locator(ticker.MaxNLocator(nbins=4,integer=True))
        self.trend_line, = self.ax_trend.plot([],[],color='#157c66',lw=1.6,drawstyle='steps-post')
        self.trend_fill = self.ax_trend.fill_between([],[],0,step='post',color='#d8ebe1',lw=0)
        self.trend_dot, = self.ax_trend.plot([],[],marker='o',ls='none',ms=5,mfc='#157c66',mec='white')

        box(1062, 731, 422, 220, C['panel'], C['edge'], 16)
        text(1082, 765, 'Cycle comparison', 22, bold=True)
        self.ratio_text = text(1463, 765, '—', 15, C['green'], True, 'right',
            bbox=dict(boxstyle='round,pad=.4',fc='#e1efe2',ec='none'))
        text(1082, 792, 'Cycles per sample', 13, C['sub'])
        self.cycle_bars_ax = fig.add_axes(rect(1164, 817, 245, 60))
        self.cycle_bars_ax.set(xlim=(0,1),ylim=(-.5,1.5))
        self.cycle_bars_ax.set_axis_off()
        self.cycle_bars_ax.barh([1,0],[1,1],height=.3,color='#e2eae2')
        self.cycle_bars = self.cycle_bars_ax.barh([1,0],[0,0],height=.3,color=['#587776','#1e886c'])
        self.cycle_values = []
        for y, label in [(832,'Software'),(862,'Hardware')]:
            text(1082, y, label, 14)
            self.cycle_values.append(text(1463, y, '—', 15, bold=True, align='right'))
        line(1082, 907, 1463, 907, C['edge'])
        self.mode_text = text(1082, 928, 'Awaiting board summary', 12.5, C['sub'])
        self.notice = text(29, 971, '', 12, C['sub'])
        self.badge = text(1482, 971, '', 12, C['green'], True, 'right')
        fig.canvas.mpl_connect('key_press_event', self.key)
        # Retain readable proportions when the desktop manager fits a laptop window.
        from matplotlib.text import Text
        self._base_fonts = [(item, item.get_fontsize()) for item in fig.findobj(Text)]
        fig.canvas.mpl_connect('resize_event', self.resize_type)

    def show_menu(self, key=None):
        previous = self._open_menu
        self._open_menu = key if key != previous else None
        for name, options in self._menus.items():
            opened = name == self._open_menu
            for option in options:
                option.ax.set_visible(opened)
                option.set_active(opened and self.interactive)
        self.fig.canvas.draw_idle()

    def choose_option(self, key, value):
        self.inputs[key].set_val(value)
        self.show_menu()

    def dismiss_outside_menu(self, event):
        if self._open_menu is None:
            return
        own_axes = [option.ax for option in self._menus[self._open_menu]]
        own_axes.append(self.buttons[self._open_menu+'_menu'].ax)
        if event.inaxes not in own_axes:
            self.show_menu()

    def resize_type(self, event):
        width, height = self.fig.get_size_inches()
        scale = min(width / (W / 100), height / (H / 100))
        for item, points in self._base_fonts:
            item.set_fontsize(points * scale)

    def fit_desktop(self):
        """Fit the initial window on Tk and Qt laptops; subsequent resizing stays manual."""
        manager = self.fig.canvas.manager
        window = getattr(manager, 'window', None)
        if hasattr(window, 'screen'):
            geometry = window.screen().availableGeometry()
            width, height = geometry.width(), geometry.height()
        elif hasattr(window, 'winfo_screenwidth'):
            width, height = window.winfo_screenwidth(), window.winfo_screenheight()
        else:
            return
        scale = min(1, (width-32)/W, (height-85)/H)
        manager.resize(round(W*scale), round(H*scale))

    @staticmethod
    def style_plot(ax, dark):
        ax.set_facecolor(C['scope'] if dark else C['panel'])
        for spine in ax.spines.values():
            spine.set_visible(False)
        ax.tick_params(which='both', length=0, pad=5, labelsize=9,
                       colors='#c1d4d1' if dark else C['sub'])
        ax.set_axisbelow(True)
        ax.grid(axis='both' if dark else 'y', color=C['grid'] if dark else C['edge'], lw=.6)
        if dark:
            ax.grid(axis='x', which='minor', color='#244044', lw=.4)

    def render(self):
        s = self.session
        fs = self.sample_rate
        self.bpm_text.set_text(str(s.bpm) if s.bpm else '—')
        self.bpm_unit.set_x((1085 + max(1, len(str(s.bpm))) * 56) / W if s.bpm else 1155 / W)
        self.rr_text.set_text(f'{s.rr_ms:.0f} ms' if s.rr_ms is not None else '—')
        self.beat_text.set_text(f'{len(s.beats):,}')
        self.sample_text.set_text(f'{s.sent:,}')
        self.mismatch_text.set_text(f'{s.mismatch_total:,}')
        self.mismatch_text.set_color(C['bad'] if s.mismatch_total else C['green'])
        failed = s.mismatch_total or s.error or s.summary_issue
        self.phase_text.set_color(C['bad'] if failed else C['green'])
        self.phase_text.set_text('Session complete' if s.phase == 'Complete' else s.phase)
        verification = s.verification
        if verification == 'HW = SW / OK' and s.config.port in ('fake','iss'):
            verification = 'NO MISMATCH FLAGS'
        self.badge.set_text(verification)
        self.badge.set_color(C['bad'] if failed else C['green'])
        target = s.total / fs if s.total else self.config.seconds
        self.time_text.set_text(f'{s.elapsed:.1f} s / {target:g} s')
        fraction = min(1, s.sent / s.total) if s.total else 0
        self.progress.set_width(381 * fraction)
        self.percent_text.set_text(f'{fraction:.0%}')
        self.details.set_text(f'Integrator ceiling  ·  {s.clipped:,} samples')

        times = [(s.sent - len(s.raw) + i) / fs for i in range(len(s.raw))]
        raw = [x/1000 for x in s.raw]
        filt = [x/1000 for x in s.filtered]
        integ = list(s.integrator)
        self.raw_line.set_data(times, raw)
        self.filt_line.set_data(times, filt)
        self.integ_line.set_data(times, integ)
        self.integ_fill.set_data(times, integ, 0)
        end = max(4, s.elapsed)
        self.ax_ecg.set_xlim(end-4, end)
        amplitudes = [v for v in raw+filt if math.isfinite(v)]
        lo, hi = min(amplitudes, default=0), max(amplitudes, default=0)
        pad = max(.08, (hi-lo)*.08)
        self.ax_ecg.set_ylim(min(-.52,lo-pad), max(1.4,hi+pad))
        peak = max((v for v in integ if math.isfinite(v)),default=0)
        self.ax_integ.set_ylim(0,max(100,peak*1.13))
        beats = [i/fs for i in s.beats if i >= s.sent-len(s.raw)]
        xs, ys = [], []
        for when in beats:
            xs.extend((when,when,math.nan))
            ys.extend((0,1,math.nan))
        self.ecg_markers.set_data(xs,ys)
        self.integ_markers.set_data(xs,ys)
        self.beat_points.set_data(beats,[.98]*len(beats))

        trend_t = [t for t,_ in s.trend]
        bpms = [b for _,b in s.trend]
        if s.bpm and s.sent and (not trend_t or trend_t[-1] != (s.sent-1)/fs):
            trend_t.append((s.sent-1)/fs)
            bpms.append(s.bpm)
        floor = min(40, min(bpms, default=50)-5)
        self.ax_trend.set(xlim=(0,max(.004,target)),ylim=(floor,max(120,max(bpms,default=115)+5)))
        self.trend_line.set_data(trend_t,bpms)
        self.trend_fill.set_data(trend_t,bpms,floor)
        self.trend_dot.set_data(trend_t[-1:],bpms[-1:])
        have_cycles = bool(s.summary) and not s.summary_issue
        self.cycle_bars_ax.set_visible(have_cycles)
        counts = [s.summary.get(k,0) for k in ('sw','hw')]
        for bar, label, count in zip(self.cycle_bars,self.cycle_values,counts):
            bar.set_width(count/max(1,*counts))
            label.set_text(str(count) if have_cycles else '—')
        self.ratio_text.set_text(f'{s.speedup:.1f}× speed-up' if have_cycles and s.speedup else '—')
        if s.config.port == 'fake':
            mode = 'Golden model · nominal cycle counts'
        elif s.config.port == 'iss':
            firmware = 'reference' if s.provenance.get('firmware') == 'supplied reference images' else 'team'
            mode = f'RISC-V simulator · {firmware} firmware · approximate cycles'
        else:
            mode = 'FPGA / UART · board-reported cycles'
        self.mode_text.set_text(mode if s.provenance else 'Awaiting board connection')
        for key in ('pause','stop'):
            enabled = self.interactive and s.phase in ('Connecting','Streaming','Paused')
            self.buttons[key].set_active(enabled)
            self.buttons[key].label.set_color(C['ink'] if enabled else '#68776c')
        if self.interactive:
            self.fig.canvas.draw_idle()
