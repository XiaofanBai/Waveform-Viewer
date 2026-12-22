function m = apnd2_measure_v1(time, y)
% Adapted from the user-supplied v1_process_folder.m, version 1.1.0.
% NumPy and SciPy attribution and license texts are in docs/licenses.
% Self-contained: production code never loads or calls the Downloads copy.
% published (v1) on one corrected trace (time in s, y in RFU), mirroring workbench.extract.extract
% under PRESETS['published (v1)']. Indices here are 1-based; comments give the Python's rule.
C = v1_constants();
t = double(time(:)).';
y = double(y(:)).';
fs = 1 / median(diff(t));
yd = medfilt_zeropad(y, C.median_window);                    % denoise `median`
n = numel(yd);
exposure = 1000 / fs;
bf = py_round(C.wide_before_ms / exposure);
af = py_round(C.after_ms / exposure);
guard = py_round(C.guard_ms / exposure);
up_win = py_round(C.up_search_ms / exposure);
mn = min(yd);
mx = max(yd);
if mx > mn
    [peaks, distanceRejected] = find_peaks_scipy(yd, mn + C.peak_height_frac * (mx - mn), ...
                             max(1, py_round(C.peak_dist_frac * fs)));
else
    peaks = zeros(0, 1);
    distanceRejected = zeros(0, 1);
end

beats = empty_beats();
for p = peaks.'
    f0 = p - 1;                                              % the Python's 0-based peak index
    if ~(f0 > guard && f0 + af < n), continue; end           % segment `segapd_wide`: edge filter
    i0 = max(0, f0 - bf) + 1;                                % window [peak - 250, peak + 850] ms,
    i1 = f0 + af + 1;                                        % clipped at the trace start
    wt = t(i0:i1);
    wy = yd(i0:i1);
    peak_det = p - i0;                                       % 0-based offset of the peak
    dwy = diff(wy);
    up_hi = min(peak_det + up_win, numel(dwy));              % activation `max_dvdt`
    if up_hi < 1, continue; end
    [dmax, foot] = max(dwy(1:up_hi));
    pk = min(peak_det, numel(wy) - 1) + 1;                   % peak `findpeaks`: the detected peak
    t0 = wt(foot) - C.pre_foot_ms / 1000;                    % baseline `min_pre_foot`:
    k0 = min(max(sum(wt < t0), 0), foot - 1);                % searchsorted(wt, t0, 'left')
    [bv, kk] = min(wy(k0 + 1:foot));
    bk = k0 + kk;
    if pk < foot || (wy(pk) - bv) <= 0, continue; end        % unusable beat (F20): dropped
    amp = wy(pk) - bv;
    apd = nan(1, numel(C.levels));
    for li = 1:numel(C.levels)                               % crossing `linear`
        lvl = wy(pk) - (C.levels(li) / 100) * amp;
        apd(li) = apd_ms(first_downcross(wt(pk:end), wy(pk:end), lvl), wt(foot), amp);
    end
    lvl_p = wy(pk) - C.plateau_repol * amp;                  % PeakTime: above 80% of amplitude
    up_t = first_upcross(wt(foot:pk), wy(foot:pk), lvl_p);
    down_t = first_downcross(wt(pk:end), wy(pk:end), lvl_p);
    beats(end + 1) = struct('win_i0', i0, 'win_i1', i1, 'foot_idx', i0 + foot - 1, ...
        'peak_idx', i0 + pk - 1, 'baseline_idx', i0 + bk - 1, 'win_t0', wt(1), ...
        'win_t1', wt(end), 'foot_t', wt(foot), 'peak_t', wt(pk), 'baseline_t', wt(bk), ...
        'peak_v', wy(pk), 'baseline_v', bv, 'amp', amp, 'dvdt', dmax * fs, ...
        'upd_ms', (wt(pk) - wt(foot)) * 1000, 'peak_time_ms', (down_t - up_t) * 1000, ...
        'apd', apd); %#ok<AGROW>
end

nb = numel(beats);
A = reshape([beats.apd], numel(C.levels), nb).';
apd_mean = nan(1, numel(C.levels));
apdv = nan(1, numel(C.levels));
for li = 1:numel(C.levels)
    a = A(:, li);
    if any(isfinite(a)), apd_mean(li) = mean(a(isfinite(a))); end
    apdv(li) = robust_mad(a);
end
m = struct('t', t, 'y', y, 'yd', yd, 'fs', fs, 'peaks', peaks, 'beats', beats, ...
           'nbeats', nb, 'apd', apd_mean, 'apdv', apdv);
% Audit height-qualified local maxima, including competing maxima within a beat.
% Count each rejection once, in distance, start and end order.
offset = peaks - 1;
m.peakAudit = struct('distanceRejected',distanceRejected, ...
    'startRejected',peaks(offset <= guard), ...
    'endRejected',peaks(offset > guard & offset + af >= n), ...
    'minimumDistanceFrames',max(1,py_round(C.peak_dist_frac*fs)), ...
    'guardFrames',guard,'postPeakFrames',af);
end


function C = v1_constants()
% Every number the recipe uses, named as in workbench/methods/segment.py.
C.version          = '1.1.0';
C.recipe           = 'published (v1)';
C.levers           = 'median x segapd_wide x max_dvdt x findpeaks x min_pre_foot x linear';
C.levels           = [30 50 80 90];
C.median_window    = 5;       % denoise `median` (scipy.signal.medfilt kernel)
C.wide_before_ms   = 250;     % segapd_wide pre-peak search span
C.after_ms         = 850;     % window span after the detected peak
C.guard_ms         = 100;     % edge-drop guard
C.peak_height_frac = 0.5;     % find_peaks height = min + frac*range
C.peak_dist_frac   = 0.55;    % find_peaks distance = round(frac*fs)
C.up_search_ms     = 20;      % max_dvdt search past the detected peak
C.pre_foot_ms      = 100;     % min_pre_foot lookback
C.min_beats        = 3;       % the >=3-beat sanity gate (ADR-0011)
C.plateau_repol    = 0.2;     % PeakTime: time above the 20%-repolarised level (80% of amplitude)
C.apcal_trim       = 20;      % AP-CAL keeps frames 20:end-20
C.apcal_medfilt    = 5;       % AP-CAL medfilt1(averagepixel, 5)
C.backcor_order    = 2;       % AP-CAL backcor(time, y, 2, 0.01, 'atq')
C.backcor_s        = 0.01;
C.backcor_fct      = 'atq';
end


function r = py_round(x)
% Python's round(): halves go to the even neighbour (MATLAB's round goes away from zero).
r = round(x);
tie = abs(x - fix(x)) == 0.5;
r(tie) = 2 * round(x(tie) / 2);
end


function y = medfilt_zeropad(x, n)
% Running median of odd length n over zero-padded edges. Equals MATLAB medfilt1(x, n) (default
% 'zeropad') and scipy.signal.medfilt(x, n); written out so no toolbox is needed.
isCol = iscolumn(x);
x = double(x(:)).';
h = (n - 1) / 2;
xp = [zeros(1, h), x, zeros(1, h)];
idx = (0:n - 1).' + (1:numel(x));
y = median(reshape(xp(idx(:)), n, numel(x)), 1);   % reshape: xp(idx) keeps xp's orientation for a 1-sample x
if isCol, y = y.'; end
end


function [locs, distanceRejected] = find_peaks_scipy(x, height, distance)
% scipy.signal.find_peaks(x, height=height, distance=distance) from SciPy 1.13: local maxima
% (a flat top reports its midpoint), then the height filter, then the distance filter that keeps
% the highest peaks first. Returns 1-based indices as a column.
% Equal heights are ranked by numpy_argsort, which copies NumPy's unstable argsort, because that is
% how SciPy decides which of several exactly-tied peaks survives the distance filter.
x = double(x(:));
n = numel(x);
locs = zeros(0, 1);
i = 2;                                        % SciPy's i = 1 (0-based)
while i < n                                   % SciPy: while i < n - 1
    if x(i - 1) < x(i)
        ia = i + 1;
        while ia < n && x(ia) == x(i)
            ia = ia + 1;
        end
        if x(ia) < x(i)
            locs(end + 1, 1) = floor(((i - 1) + (ia - 2)) / 2) + 1; %#ok<AGROW> plateau midpoint
            i = ia;
        end
    end
    i = i + 1;
end
locs = locs(x(locs) >= height);
d = ceil(distance);
keep = true(numel(locs), 1);
order = numpy_argsort(x(locs));               % SciPy: np.argsort(priority) -- unstable on ties
for p = numel(locs):-1:1
    j = order(p);
    if ~keep(j), continue; end
    k = j - 1;
    while k >= 1 && locs(j) - locs(k) < d
        keep(k) = false;
        k = k - 1;
    end
    k = j + 1;
    while k <= numel(locs) && locs(k) - locs(j) < d
        keep(k) = false;
        k = k + 1;
    end
end
distanceRejected = locs(~keep);
locs = locs(keep);
end


function idx = numpy_argsort(v)
% np.argsort(v) -- kind='quicksort', float64 -- as NumPy 1.26.4 runs it on a machine without AVX-512
% (arm64, or x86 without AVX512_SKX): the UNSTABLE introsort aquicksort_ of numpy/core/src/npysort/
% quicksort.cpp, ported line for line. SciPy's find_peaks breaks height ties through it, so the
% survivor of an exact tie depends on this exact swap sequence. Returns 1-based indices, a column.
% Positions pl, pr, pm, ip, jp, kp are 1-based positions in idx; idx holds 1-based indices into v.
% (On an AVX-512 x86 machine NumPy uses a SIMD sort instead, whose tie order can differ.)
v = double(v(:));
num = numel(v);
idx = (1:num)';
if num < 2, return; end
SMALL_QUICKSORT = 15;
pl = 1;
pr = num;
stack = zeros(1, 128);                        % PYA_QS_STACK: two positions per pushed partition
sp = 0;
depth = zeros(1, 128);
dp = 0;
cdepth = npy_get_msb(num) * 2;
while true
    if cdepth < 0
        % depth limit hit: heapsort this partition, then pop (C: aheapsort_ ; goto stack_pop)
        idx(pl:pr) = numpy_aheapsort(v, idx(pl:pr));
    else
        while (pr - pl) > SMALL_QUICKSORT
            % quicksort partition: median of three
            pm = pl + floor((pr - pl) / 2);
            if np_less(v(idx(pm)), v(idx(pl))), idx([pm pl]) = idx([pl pm]); end
            if np_less(v(idx(pr)), v(idx(pm))), idx([pr pm]) = idx([pm pr]); end
            if np_less(v(idx(pm)), v(idx(pl))), idx([pm pl]) = idx([pl pm]); end
            vp = v(idx(pm));
            ip = pl;
            jp = pr - 1;
            idx([pm jp]) = idx([jp pm]);
            while true
                ip = ip + 1;                  % do { ++pi } while (less(v[*pi], vp))
                while np_less(v(idx(ip)), vp), ip = ip + 1; end
                jp = jp - 1;                  % do { --pj } while (less(vp, v[*pj]))
                while np_less(vp, v(idx(jp))), jp = jp - 1; end
                if ip >= jp, break; end
                idx([ip jp]) = idx([jp ip]);
            end
            kp = pr - 1;
            idx([ip kp]) = idx([kp ip]);
            % push the larger partition, keep working on the smaller
            if (ip - pl) < (pr - ip)
                stack(sp + 1:sp + 2) = [ip + 1, pr];
                pr = ip - 1;
            else
                stack(sp + 1:sp + 2) = [pl, ip - 1];
                pl = ip + 1;
            end
            sp = sp + 2;
            cdepth = cdepth - 1;
            dp = dp + 1;
            depth(dp) = cdepth;
        end
        % insertion sort of the (at most 16-element) partition
        for ip = pl + 1:pr
            vi = idx(ip);
            vp = v(vi);
            jp = ip;
            kp = ip - 1;
            while jp > pl && np_less(vp, v(idx(kp)))
                idx(jp) = idx(kp);
                jp = jp - 1;
                kp = kp - 1;
            end
            idx(jp) = vi;
        end
    end
    % stack_pop
    if sp == 0, break; end
    pr = stack(sp);
    pl = stack(sp - 1);
    sp = sp - 2;
    cdepth = depth(dp);
    dp = dp - 1;
end
end


function a = numpy_aheapsort(v, a)
% NumPy 1.26.4 aheapsort_ (npysort_heapsort.h), the depth-limit fallback of aquicksort_, ported line
% for line. numpy_aheapsort(v) is np.argsort(v, kind='heapsort') + 1; numpy_aheapsort(v, a) heapsorts
% the 1-based indices a by v(a), in place of the C pointer `tosort`. The C code offsets the array by
% one (a = tosort - 1) so its indexing is 1-based, which is already MATLAB's.
v = double(v(:));
if nargin < 2, a = (1:numel(v))'; else, a = a(:); end
n = numel(a);
for l = floor(n / 2):-1:1
    tmp = a(l);
    i = l;
    j = 2 * l;
    while j <= n
        if j < n && np_less(v(a(j)), v(a(j + 1))), j = j + 1; end
        if np_less(v(tmp), v(a(j)))
            a(i) = a(j);
            i = j;
            j = j + j;
        else
            break;
        end
    end
    a(i) = tmp;
end
while n > 1
    tmp = a(n);
    a(n) = a(1);
    n = n - 1;
    i = 1;
    j = 2;
    while j <= n
        if j < n && np_less(v(a(j)), v(a(j + 1))), j = j + 1; end
        if np_less(v(tmp), v(a(j)))
            a(i) = a(j);
            i = j;
            j = j + j;
        else
            break;
        end
    end
    a(i) = tmp;
end
end


function tf = np_less(a, b)
% npy::double_tag::less -- NaN sorts last.
tf = a < b || (b ~= b && a == a);
end


function d = npy_get_msb(n)
% floor(log2(n)) for n >= 1 (NumPy's npy_get_msb).
d = 0;
n = floor(n / 2);
while n > 0
    d = d + 1;
    n = floor(n / 2);
end
end


function ct = first_downcross(t, y, lvl)
% workbench crossing._first_downcross: the first k with y(k) >= lvl >= y(k+1), interpolated.
k = find(y(1:end - 1) >= lvl & y(2:end) <= lvl, 1);
if isempty(k), ct = NaN; return; end
denom = y(k) - y(k + 1);
if denom ~= 0, frac = (y(k) - lvl) / denom; else, frac = 0; end
ct = t(k) + frac * (t(k + 1) - t(k));
end


function ut = first_upcross(t, y, lvl)
% The first time y rises to lvl, interpolated; t(1) when y already starts at or above lvl.
if y(1) >= lvl, ut = t(1); return; end
k = find(y(1:end - 1) < lvl & y(2:end) >= lvl, 1);
if isempty(k), ut = NaN; return; end
ut = t(k) + (lvl - y(k)) / (y(k + 1) - y(k)) * (t(k + 1) - t(k));
end


function v = robust_mad(x)
% workbench.extract.robust_mad: 1.4826 x the median absolute deviation, finite values only.
x = x(isfinite(x));
if isempty(x), v = NaN; return; end
v = 1.4826 * median(abs(x - median(x)));
end


function b = empty_beats()
% A 0x0 beat array carrying every beat field, so code reading fields of "no beats" still works.
b = struct('win_i0', {}, 'win_i1', {}, 'foot_idx', {}, 'peak_idx', {}, 'baseline_idx', {}, ...
           'win_t0', {}, 'win_t1', {}, 'foot_t', {}, 'peak_t', {}, 'baseline_t', {}, ...
           'peak_v', {}, 'baseline_v', {}, 'amp', {}, 'dvdt', {}, 'upd_ms', {}, ...
           'peak_time_ms', {}, 'apd', {});
end


function a = apd_ms(ct, foot_t, amp)
% workbench crossing._apd: NaN for no crossing, a non-positive amplitude, or a crossing before
% the foot; otherwise the crossing time after activation in ms.
if ~isfinite(ct) || amp <= 0 || ct < foot_t
    a = NaN;
else
    a = (ct - foot_t) * 1000;
end
end


