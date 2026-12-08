# AllenNeuralDynamics/aind-ephys-pipeline-refactor: Output

## Introduction

This document describes the output produced by the pipeline. The steps run in the Nextflow work directory, and the
workflow outputs (the `output {}` block of `main.nf`) publish their results to the results directory: the
pipeline's `outputDir`: `RESULTS_PATH`, or `-output-dir` when given (`nextflow.config`). Each job's results are
published as soon as its task finishes, renamed into the layout below; the session-level files (AIND metadata, the
quality control report, NWB files, provenance) when their step finishes. Converted SpikeGLX, Open Ephys and NWB
streams are written to `raw/` directly by the conversion step.

## Pipeline overview

The pipeline is built using [Nextflow](https://www.nextflow.io/) and processes data with the following steps. The
steps marked *per job* run once for each job: job planning splits each sample sheet row into one job per shank
(channel group) and, with `preprocessing_split_segments`, recording segment.

- [Conversion](#conversion) (`EPHYS_CONVERT`, SpikeGLX, Open Ephys and NWB rows only)
- [Preprocessing](#preprocessing) (`EPHYS_PLAN` per sample sheet row, then `EPHYS_PREPROCESSING` per job)
- [Spike sorting](#spike-sorting) (`KILOSORT25_SPIKESORT`, `KILOSORT4_SPIKESORT`, `SPYKINGCIRCUS2_SPIKESORT`,
  `LUPIN_SPIKESORT` or `DARTSORT_SPIKESORT`, per job)
- [Postprocessing](#postprocessing) (`EPHYS_POSTPROCESSING`, per job)
- [Curation](#curation) (`EPHYS_CURATION`, per job)
- [Visualization](#visualization) (`EPHYS_VISUALIZATION`, per job)
- [AIND metadata](#aind-metadata) (`EPHYS_METADATA`)
- [Quality control](#quality-control) (`EPHYS_QUALITYCONTROL` per job, `EPHYS_QCCOLLECTOR`)
- [NWB export](#nwb-export) (`NWB_ECEPHYS`, `NWB_UNITS`)
- [Provenance](#provenance) (`EPHYS_PROVENANCE`)
- [Nextflow reports](#nextflow-reports)

### Conversion

For SpikeGLX, Open Ephys and NWB rows, `EPHYS_CONVERT` reads the row's stream (and its LFP stream), slices it to
the row's interval and writes it once as a compressed Zarr to the work directory, so the following steps read it in
place like an AIND stream. Not published.

### Preprocessing

`EPHYS_PLAN` opens each row's stream in place (metadata and timestamps only), slices it to the row's interval and
splits it into jobs (per recording segment and shank, e.g. for NP2.0 four-shank probes), writing a
`job_<recording>.json` description of each that the following steps read (not published).
[aind-ephys-preprocessing](https://github.com/AllenNeuralDynamics/aind-ephys-preprocessing) (`EPHYS_PREPROCESSING`,
one task per job) then prepares each job's recording:

- phase shift correction
- highpass (default) or bandpass filtering
- denoising: bad channel removal, then common median reference (`cmr`) or highpass spatial filter (`destripe`)
- motion estimation, and optionally correction

Recordings shorter than `preprocessing_min_preprocessing_duration` or with too many bad channels are skipped.

Published per job to `preprocessed/<recording>.json` (and the motion to `preprocessed/motion/<recording>`).

### Spike sorting

The selected sorter (`--sorter`, default `kilosort4`) runs on each preprocessed job:

- [Kilosort2.5](https://github.com/AllenNeuralDynamics/aind-ephys-spikesort-kilosort25) (`KILOSORT25_SPIKESORT`, GPU)
- [Kilosort4](https://github.com/AllenNeuralDynamics/aind-ephys-spikesort-kilosort4) (`KILOSORT4_SPIKESORT`, GPU)
- [SpykingCircus2](https://github.com/AllenNeuralDynamics/aind-ephys-spikesort-spykingcircus2) (`SPYKINGCIRCUS2_SPIKESORT`)
- [Lupin](https://github.com/AllenNeuralDynamics/aind-ephys-spikesort-lupin) (`LUPIN_SPIKESORT`)
- [DARTsort](https://github.com/AllenNeuralDynamics/aind-ephys-spikesort-dartsort) (`DARTSORT_SPIKESORT`, GPU)

Published per job to `spikesorted/<recording>` (successful sorts).

### Postprocessing

[aind-ephys-postprocessing](https://github.com/AllenNeuralDynamics/aind-ephys-postprocessing) combines the
preprocessed recording and the sorting into a SpikeInterface `SortingAnalyzer`:

- removal of duplicate units (`postprocessing_duplicate_threshold`)
- computation of the *extensions* in `postprocessing_extensions`: random spikes, noise levels, waveforms, templates,
  spike amplitudes, template similarity, correlograms, ISI histograms, unit locations, spike locations, template
  metrics, principal components, amplitude scalings, valid unit periods and quality metrics

Only `random_spikes` and `templates` are required; the others can be switched off (see
[usage.md](usage.md#setting-step-parameters)).

Published per job to `postprocessed/<recording>.zarr`. The following steps read the analyzer in place (only
the arrays they use), without copying it into their tasks.

### Curation

[aind-ephys-curation](https://github.com/AllenNeuralDynamics/aind-ephys-curation) labels the units:

- quality-metric thresholds (`curation_qc_thresholds_*`, by default on refractory period contamination, presence
  ratio and amplitude cutoff), stored as the `default_qc` property (`True`/`False`)
- noise, MUA or SUA classification with the
  [UnitRefine](https://www.biorxiv.org/content/10.1101/2025.03.30.645770v1.full) pretrained classifiers, stored as
  the `decoder_label` property
- good, MUA or noise classification with [Bombcell](https://zenodo.org/records/8172822)
- automatic merge suggestions with [SLAy](https://www.biorxiv.org/content/10.1101/2025.06.20.660590v2)

Curation also saves the curated sorting, with the unit labels as unit properties, and `curation.json`; published
per job to `curated/<recording>`. The analyzer in `postprocessed/` is not modified: its labels are in
`curated/<recording>` and in the unit labels table.

### Visualization

[aind-ephys-visualization](https://github.com/AllenNeuralDynamics/aind-ephys-visualization) creates, for each job:

- *timeseries*: snippets of raw and preprocessed data, drift map and motion plots, also saved as static images
- *sorting_summary*: an interactive view to inspect and curate the spike sorting results

The interactive views are uploaded to [Figpack](https://figpack.org/) when it is configured (see
[usage.md](usage.md#figpack)).

The links are gathered in `visualization_output.json` by the AIND metadata step.

### AIND metadata

`EPHYS_METADATA` (from [aind-ephys-results-collector](https://github.com/AllenNeuralDynamics/aind-ephys-results-collector))
writes the session-level AIND metadata from small JSON files only: `processing.json` (every step's data process,
merged with the session's own processing record), the derived `data_description.json`, `visualization_output.json`
and a copy of the session's other metadata files. Published at the root of the results directory.

### Quality control

[aind-ephys-processing-qc](https://github.com/AllenNeuralDynamics/aind-ephys-processing-qc) runs quality control
checks on each job's results (`EPHYS_QUALITYCONTROL`, one task per job, from that job's own outputs: it starts as
soon as the job's visualization is done, without waiting for the other jobs), and
[aind-ephys-qc-collector](https://github.com/AllenNeuralDynamics/aind-ephys-qc-collector) merges them into a
single quality control report with its figures (`EPHYS_QCCOLLECTOR`). The collector's outputs are published at the
root of the results directory.

### NWB export

- `NWB_LFP` ([aind-ecephys-nwb](https://github.com/AllenNeuralDynamics/aind-ecephys-nwb)) computes the LFP of each
  sample sheet row in parallel, right after its preprocessing (when `nwb_ecephys_write_lfp` is on, the default).
- `NWB_ECEPHYS` writes session and subject information, the ecephys metadata, the LFP and, optionally, raw data
  (`nwb_ecephys_write_raw`, default off).
- [aind-units-nwb](https://github.com/AllenNeuralDynamics/aind-units-nwb) (`NWB_UNITS`) adds the sorted and curated
  units to these files, from each job's analyzer (read in place) and unit labels.

There is one NWB file per block/segment, containing all the streams (probes) of that block/segment. The backend is
Zarr by default (`nwb_ecephys_backend`: `zarr` or `hdf5`). Published to `nwb/`.

### Provenance

`EPHYS_PROVENANCE` writes `provenance.json` at the root of the results directory, with:

- the pipeline URL and version (also the tag of the container images), the sorter and the command line
- the parameters of the run (`parameters`): the defaults from `nextflow.config` with `-params-file` and
  command line values applied, as the modules passed them to the steps

### Nextflow reports

The pipeline does not write Nextflow run reports by default. Ask for them on the command line, e.g.:

```bash
nextflow run main.nf -profile docker --input samplesheet.csv \
    -with-report results/nextflow/report.html -with-timeline results/nextflow/timeline.html \
    -with-trace results/nextflow/trace.txt -with-dag results/nextflow/dag.html
```

- `report.html`: resource usage and task details
- `timeline.html`: timeline of all tasks
- `trace.txt`: one line per task (status, resources, duration)
- `dag.html`: the workflow graph

## Directory structure

```
<outputDir>/
├── preprocessed/                 # preprocessing
│   ├── <recording>.json          #   preprocessed recording, one per stream
│   └── motion/<recording>/       #   estimated motion
├── spikesorted/                  # raw spike sorting output, one folder per stream
│   └── motion/<recording>/       #   motion estimated by the sorter, when available
├── postprocessed/                # SortingAnalyzer (Zarr), one per stream
├── curated/                      # curated sorting, one folder per stream
│   └── <recording>/curation.json
├── raw/<id>_<start>s-<end>/      # converted SpikeGLX / Open Ephys / NWB streams (Zarr), referenced by the analyzers
├── visualization_output.json     # links to the interactive visualizations, per stream
├── processing.json               # processing steps, parameters and execution times
├── data_description.json         # the derived data asset (AIND metadata), plus the session's other metadata files
├── quality_control/              # quality control figures
├── quality_control.json          # quality control report
├── nwb/                          # NWB files, one per block/segment
└── provenance.json               # pipeline version, run settings, parameters
```

### Loading the results with SpikeInterface

`preprocessed/`: the preprocessed recording and the motion estimate.

```python
import spikeinterface as si
import spikeinterface.preprocessing as spre

recording_preprocessed = si.load(
    "path-to-preprocessed.json",
    base_folder="path-to-raw-data-parent"
)
motion_info = spre.load_motion_info("path-to-motion-folder")
```

`spikesorted/`: the raw spike sorting output.

```python
sorting_raw = si.load("path-to-spikesorted-folder")
```

`curated/`: the sorting after duplicate removal and curation, with the unit labels.

```python
sorting_curated = si.load("path-to-curated-folder")

default_qc = sorting_curated.get_property("default_qc")        # True/False for QC pass
decoder_label = sorting_curated.get_property("decoder_label")  # noise/MUA/SUA
```

`postprocessed/`: the `SortingAnalyzer` with all the extensions.

```python
sorting_analyzer = si.load("path-to-postprocessed-folder.zarr")

unit_locations = sorting_analyzer.get_extension("unit_locations").get_data()
qm = sorting_analyzer.get_extension("quality_metrics").get_data()
```

The `default_qc` and `decoder_label` properties are also included in the `SortingAnalyzer`:
`sorting_analyzer.get_sorting_property("default_qc")`.
