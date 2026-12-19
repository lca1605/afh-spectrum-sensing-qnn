# Automatic channel assessment and hopset pipeline

The post-FFT adaptive path is now:

```text
FFT bins
  -> power/log2/INT8 feature
  -> QNN classifier
  -> channel_quality_mapper (candidate map)
  -> hop_policy (class-aware map)
  -> channel_enable_map
  -> hopset_manager
  -> hop_channel
```

`rtl/top/afh_adaptive_top.v` connects the complete post-FFT path. The 256-point
FFT itself remains external, as before.

## Default channel mapping

The 256 ordered frequency features are split into 16 contiguous channels:

| Channel | Feature/FFT-bin indexes |
|---:|---:|
| 0 | 0..15 |
| 1 | 16..31 |
| ... | ... |
| 15 | 240..255 |

This mapping assumes the FFT output is already in the desired frequency order.
If an FFT IP emits bit-reversed or unshifted ordering, reorder its bins before
this pipeline.

## Generic quality rule

For each frame, the mapper averages the features in every channel. The noise
floor is estimated from the mean of the four quietest channel averages. A
channel is considered bad above `noise_floor + BAD_MARGIN` and good below
`noise_floor + GOOD_MARGIN`.

Defaults:

- `BAD_MARGIN = 12` INT8 feature units;
- `GOOD_MARGIN = 8` INT8 feature units;
- two consecutive bad frames exclude a channel;
- three consecutive good frames re-enable it.

Because one `log2(power)` step becomes four feature units, the default bad
margin is roughly three log2-power steps (about 9 dB). This is a generic
starting point for the synthetic data, not a calibrated RF threshold.

The collector accepts one feature per clock and ignores valid gaps. Channel
analysis runs in parallel with collection of the next frame. An unexpected
throughput conflict pulses `analysis_overrun_o`.

## Main interfaces

- `channel_quality_mapper.v`: features to candidate channel map.
- `hop_policy.v`: combines the candidate map with the QNN class. `free` and
  `normal` keep the map; `tone`, `sweep` and `barrage` expand the exclusion
  radius by 1, 2 and 3 adjacent channels respectively.
- `channel_hopset_top.v`: mapper plus hopset manager; useful for feature-level
  integration and tests.
- `afh_adaptive_top.v`: FFT-bin preprocessing, QNN, mapper and hopset manager.

The mapper's threshold rule remains the baseline. `hop_policy` applies the QNN
class only after the candidate map and the matching `qnn_done_o` are available,
so a class from one frame cannot modify another frame's map.

## Simulation

```bash
/home/lecong1605/altera/26.3/questa_fse/linux_x86_64/vsim -c \
  -do "do scripts/run.do; quit -f"
```

The tests cover uniform background-noise changes, valid gaps, two-frame
exclusion, three-frame recovery, forbidden-channel avoidance and the complete
FFT-feature-to-hop output connection.
