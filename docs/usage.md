# AllenNeuralDynamics/aind-ephys-pipeline-refactor: Usage

## Introduction

aind-ephys-pipeline processes an extracellular electrophysiology session through a series of discrete steps:
conversion (SpikeGLX, Open Ephys and NWB input), preprocessing, spike sorting, postprocessing, curation, visualization, results collection,
quality control and NWB export (see [output.md](output.md) for what each step produces).

Each step is a Nextflow process that runs in its own container, and its code is the step's script in `bin/`
(`bin/<step>.py`). Containerized environments plus the step code in this repository make every run of a given
pipeline version reproducible.

Nextflow runs the key steps (preprocessing, spike sorting, postprocessing, curation, visualization and quality
control) in parallel across independent jobs: *blocks* (Open Ephys *experiments*), *streams* (probes), *groups*
(shanks of multi-shank probes) and optionally *segments* (Open Ephys *recordings*). For example, 3 Neuropixels 2.0
four-shank probes recorded in 3 experiments with 3 recordings each give 3 (blocks) x 3 (segments) x 3 (streams)
x 4 (groups) = 108 jobs. Here *parallel* means independent tasks, scheduled by Nextflow as CPUs and memory allow,
not threads within one task.

### Requirements

- [Nextflow](https://www.nextflow.io/docs/latest/install.html) 25.10.4 or newer (required by the
  [nf-schema](https://nextflow-io.github.io/nf-schema/) plugin that validates the parameters)
- a container runtime: [Docker](https://docs.docker.com/engine/install/) (19.03+ for GPUs), Apptainer or Singularity
- an NVIDIA GPU and driver (`nvidia-smi`) for the GPU sorters (Kilosort2.5, Kilosort4, DARTsort). GPU tasks stop
  with an error if no GPU is visible; there is no CPU fallback.
- optional: a [Figpack](https://figpack.org/) API key, to upload the interactive visualizations (see
  [Figpack](#figpack))

## Input

The input is a **sample sheet** (CSV), given with `--input samplesheet.csv`: one row per stream (probe) to process,
with its format, where it is, which stream, and the interval to work on.

```csv
id,format,path,stream,start,end
probeA,aind,s3://<bucket>/ecephys_<session>/ecephys/ecephys_compressed/experiment1_Record Node 101#Neuropix-PXI-100.ProbeA-AP.zarr,,0,600
probeB,aind,s3://<bucket>/ecephys_<session>/ecephys/ecephys_compressed/experiment1_Record Node 101#Neuropix-PXI-100.ProbeB-AP.zarr,,,
```

| Column | Required | Description |
| --- | --- | --- |
| `id` | yes | A unique name for the row, without spaces. |
| `format` | yes | `aind`, `spikeglx`, `openephys` or `nwb` (below). |
| `path` | yes | Where the data is (below): `s3://`, an absolute path, or for NWB also `https://`. |
| `stream` | per format | Which stream of the data (below). |
| `start` | no | Start of the interval, in seconds from the start of each recording segment; empty: from the start. |
| `end` | no | End of the interval, in seconds; empty: to the end. |

| `format` | `path` | `stream` | How it is read |
| --- | --- | --- | --- |
| `aind` | the stream's Zarr in the session's `ecephys_compressed/` folder (`s3://`) | empty (the URI names it) | in place on S3 |
| `spikeglx` | the SpikeGLX run folder (e.g. `…/run_g0`) | the stream, e.g. `imec0.ap` (required) | converted once to Zarr |
| `openephys` | the folder holding the `Record Node*` folders | `<experiment>_<stream>`, e.g. `experiment1_Record Node 101#Neuropix-PXI-100.ProbeA-AP` (required) | converted once to Zarr |
| `nwb` | the `.nwb` file (HDF5) | the electrical series, e.g. `acquisition/ElectricalSeriesAP`; optional when the file has one acquisition series of at least 10 kHz | converted once to Zarr |

- **AIND streams are read in place.** Each step reads only the chunks of its stream and interval that it needs,
  straight from S3. The session follows the AIND layout ([aind-file-standards](https://github.com/AllenNeuralDynamics/aind-file-standards/blob/ce0aa517a40064d1ac9764d42c9efe4ae5c61f7b/file_formats/ecephys.md));
  the older layout without `ecephys/` is accepted too.
- **SpikeGLX, Open Ephys and NWB are converted once.** Their readers need local files, so `EPHYS_CONVERT` stages the
  row's folder or file once, reads the stream, slices it to the interval and writes it as a compressed Zarr (and its
  LFP stream: SpikeGLX `imec<N>.lf`, Open Ephys `…-LFP`) to the work directory. Every following step reads that Zarr
  in place, exactly like an AIND stream. The conversion task needs disk space for the staged folder or file.
- **The matching LFP stream** is used automatically when it exists (AIND: the sibling `…-LFP.zarr`).
- **One format and one session per run.** The session is the folder above `ecephys_compressed/` (AIND), or the
  data folder or NWB file (other formats); all rows must share it. List all the probes of the session, or only some;
  a stream cannot appear twice.
- **Metadata.** The session's top-level `*.json` files (`data_description.json`, `subject.json`, ...) are staged
  into the steps that need them: required for AIND, optional for the other formats (any `*.json` next to the data).
  The session name comes from `data_description.json`, else from the folder or NWB file name.
- The sheet is checked when the pipeline starts (a missing or duplicated `id`, a `path` or `stream` that does not
  fit the format, mixed formats or sessions, `start` not before `end`): the pipeline stops before running anything.
- A row with an interval is processed even if the interval is shorter than
  `preprocessing_min_preprocessing_duration`.

An example is in [`assets/samplesheet.csv`](../assets/samplesheet.csv). Reading from S3 uses the credentials of
the environment the tasks run in (on AWS Batch, the job's IAM role); a public bucket is read anonymously.

### Splitting into jobs

Preprocessing opens each row's stream and splits it into one job per recording segment and shank (channel group,
e.g. the four shanks of an NP2.0 probe). Every step after preprocessing runs once per job, in parallel.

| Parameter | Default | Description |
| --- | --- | --- |
| `preprocessing_split_segments` | `true` | Process each recording segment independently; `false` concatenates the segments. |
| `preprocessing_split_groups` | `true` | Process electrode groups (e.g. shanks) as separate jobs; `false` combines them. |
| `preprocessing_skip_timestamps_check` | `false` | Skip the validation of sample timestamps. |

## Running the pipeline

The typical command for running the pipeline is:

```bash
nextflow run main.nf -profile docker --input samplesheet.csv -output-dir ./results
```

This launches the pipeline with the `docker` profile (see [Profiles](#profiles)). The following are created in the
launch directory:

```bash
work/                # Nextflow working directory: one folder per task
results/             # Pipeline results (outputDir, see below)
.nextflow.log        # Nextflow log file
```

The results directory is the pipeline's `outputDir` in `nextflow.config`: the `RESULTS_PATH` environment variable
(set by launchers such as Code Ocean), or `-output-dir <dir>` (a local path or an `s3://` URI), which overrides it.
Every published output (see [output.md](output.md)) is copied there, as declared in the `output {}` block of
`main.nf`. With neither, the pipeline stops before running a task. `--outdir` is not used; a launcher that still
passes it is not stopped (`validation.ignoreParams`).

Since `main.nf` is at the repository root, the pipeline can also be run straight from GitHub. Pin a release with
`-r` so that the same code and containers are used every time:

```bash
nextflow run AllenNeuralDynamics/aind-ephys-pipeline-refactor -r <version> -profile docker --input samplesheet.csv
```

Nextflow caches the pipeline code; get the latest version of a branch with
`nextflow pull AllenNeuralDynamics/aind-ephys-pipeline-refactor`.

Add `-resume` to restart a run, reusing the tasks that have already completed. The pipeline keeps the parameter
file it gives to the steps unchanged between runs when the parameters do not change, so `-resume` caches as
expected.

> [!NOTE]
> The parameters are validated against `nextflow_schema.json` when the pipeline starts. If any is invalid, the
> pipeline stops before running a process and lists the invalid parameters.

### Reproducibility

The pipeline version is `manifest.version` in `nextflow.config`. The container images are tagged with that
version, so a given pipeline version always runs the same images and the same step code. The image of
every process is set in one place, the `CONTAINERS` section of `nextflow.config` (one `withName` selector per
image); edit it there to use another registry, image or tag.

## Profiles

Select the container runtime with `-profile`. It is not detected automatically: always give one of `docker`,
`apptainer` or `singularity`. Tasks run on the machine that runs Nextflow (local executor).

| Profile | Description |
| --- | --- |
| `docker` | Run every task with Docker on the local machine. Public S3 data is read anonymously. |
| `apptainer` | Run every task with Apptainer. Sets `PYTHONNOUSERSITE=1` so user site-packages are not used. |
| `singularity` | Same as `apptainer`, with Singularity. |

### Running locally

```bash
nextflow -log ./results/nextflow/nextflow.log \
    run main.nf -profile docker \
    --input samplesheet.csv \
    -output-dir ./results \
    -resume
```

Nextflow only runs as many tasks at once as fit in the machine's CPUs and memory.

## Parameters

Every parameter and its default is defined in the `params {}` block of [`nextflow.config`](../nextflow.config) and
described in [`nextflow_schema.json`](../nextflow_schema.json). At start-up every parameter is checked against the
schema (types, allowed values); an unknown parameter, e.g. a typo, stops the pipeline.

- **pipeline options**: `--input` and `--sorter`;
- **step parameters**: flat parameters named after their step or sorter: `preprocessing_*`, `kilosort4_*`,
  `kilosort25_*`, `spykingcircus2_*`, `lupin_*`, `dartsort_*`, `postprocessing_*`, `curation_*`, `nwb_ecephys_*` and
  `nwb_units_*`. Only the chosen sorter's parameters are used; the other sorters' keep their defaults and are
  ignored. Each module passes its parameters to its script as flags:
  `params.preprocessing_filter_type` becomes `preprocessing.py --filter_type highpass`,
  `params.kilosort4_batch_size` becomes `spikesort_kilosort4.py --sorter.batch_size 60000`.
  The task's `.command.sh` shows every value a step received.

In `nextflow_schema.json` (and so in launchers that read it) the parameters are grouped by step, with one group per
sorter titled e.g. "Kilosort4 (used when sorter = kilosort4)".

A value is a parameter only when the pipeline sets it to something other than the library default, when it is
commonly tuned (e.g. `kilosort4_batch_size`, the detection thresholds), or when the pipeline needs it (e.g.
`preprocessing_split_groups`). Every other setting uses the default of the library the step calls (SpikeInterface,
Kilosort, DARTsort, ...), for the versions pinned in the images. Two fixed sets live in their scripts as constants:
the Bombcell curation thresholds (`bin/curation.py`) and the plot settings (`bin/visualization.py`). To change a value
that is not a parameter, add it as one (see [Updating or customizing a step](#updating-or-customizing-a-step)).

### Pipeline options

| Parameter | Default | Description |
| --- | --- | --- |
| `--input` | required | The sample sheet (see [Input](#input)). |
| `--sorter` | `kilosort4` | Spike sorter: `kilosort25`, `kilosort4`, `spykingcircus2`, `lupin` or `dartsort`. |

### Setting step parameters

Set them like any Nextflow parameter; later ones win:

1. the defaults in `nextflow.config`;
2. a JSON or YAML parameter file, passed with Nextflow's `-params-file`. It is **merged over the defaults**, so it
   only needs the values you want to change:

   ```json
   {
       "preprocessing_split_groups": false,
       "preprocessing_filter_type": "bandpass"
   }
   ```

   ```bash
   nextflow run main.nf -profile docker --input samplesheet.csv -output-dir results -params-file my_params.json
   ```

3. the command line:

   ```bash
   --preprocessing_filter_type bandpass
   --kilosort4_batch_size 30000
   ```

   Every value is a single value (text, a number or a boolean), so it can be given on the command line or in a
   launcher. Lists are comma-separated text, e.g. `--postprocessing_extensions random_spikes,waveforms,quality_metrics`
   (also `postprocessing_qm_metric_names`, `postprocessing_qm_silhouette_method`,
   `preprocessing_bad_channels_channel_filters`, `kilosort25_projection_threshold`); each item is checked.

### Postprocessing extensions

`postprocessing_extensions` lists the SpikeInterface extensions to compute (default: all of them); each listed
extension is computed with its `postprocessing_<extension>_*` parameters where it has any and with SpikeInterface's
defaults otherwise, and an extension left out of the list is not computed. `random_spikes` is required. `templates`, `spike_amplitudes`,
`amplitude_scalings` and `valid_unit_periods` have no parameters and are always computed. For example, this computes
only `random_spikes`, `templates`, `spike_amplitudes`, `amplitude_scalings`, `valid_unit_periods`, `correlograms` and
`unit_locations`:

```json
{
    "postprocessing_extensions": "random_spikes,correlograms,unit_locations"
}
```

With this configuration the curation step is skipped, since it relies on the `quality_metrics` and
`template_metrics` extensions.

### A faster run

To trade some outputs for speed (what the removed `--runmode fast` did), skip motion estimation, the LFP export, and
the principal components and spike locations, in a parameter file:

```json
{
    "preprocessing_motion_compute": false,
    "nwb_ecephys_write_lfp": false,
    "postprocessing_extensions": "random_spikes,noise_levels,waveforms,template_similarity,correlograms,isi_histograms,unit_locations,template_metrics,quality_metrics"
}
```

### Viewing the defaults

To see every default, read [`nextflow.config`](../nextflow.config) or run, from the repository root:

```bash
nextflow config -flat
```

To get the full set of step parameter defaults as one JSON file (a `-params-file`, e.g. as a starting point
for your own), run (requires Nextflow):

```bash
python tests/export_default_params.py -o defaults.json
```

### Most-used step parameters

| Parameter | Default | Description |
| --- | --- | --- |
| `preprocessing_filter_type` | `highpass` | `highpass` (300 Hz) or `bandpass` (300-6000 Hz). |
| `preprocessing_denoising_strategy` | `cmr` | `cmr` (common median reference) or `destripe` (highpass spatial filter). |
| `preprocessing_remove_out_channels` / `preprocessing_remove_bad_channels` | `true` / `true` | Remove channels outside the brain / dead and noisy channels. |
| `preprocessing_max_bad_channel_fraction` | `0.5` | Skip the recording if more than this fraction of channels is bad. |
| `preprocessing_min_preprocessing_duration` | `120` | Recordings shorter than this (seconds) are skipped. |
| `preprocessing_motion_compute` / `preprocessing_motion_apply` | `true` / `false` | Estimate motion (always saved) / interpolate the traces with it. |
| `preprocessing_motion_preset` | `dredge_fast` | Motion preset: `dredge`, `dredge_fast`, `nonrigid_accurate`, `nonrigid_fast_and_accurate`, `rigid_fast`, `kilosort_like`. |
| `kilosort4_skip_motion_correction` / `kilosort25_skip_motion_correction` | `false` | Turn off the sorter's own motion correction. |
| `<sorter>_*` | see `nextflow.config` | The sorter's settings that differ from its defaults or are commonly tuned (e.g. `kilosort4_batch_size`, `kilosort25_detect_threshold`, `dartsort_voltage_threshold`). |
| `postprocessing_use_motion_corrected` | `false` | Apply the estimated motion before computing the extensions. |
| `postprocessing_duplicate_threshold` | `0.9` | Template similarity above which units are duplicates (the unit with fewer spikes is removed). |
| `postprocessing_sparsity_radius_um` | `100` | Radius of the channels kept for each unit. |
| `postprocessing_extensions` | all | Extensions to compute (see [Postprocessing extensions](#postprocessing-extensions)). |
| `postprocessing_qm_metric_names` | see `nextflow.config` | Quality metrics to compute. |
| `curation_qc_thresholds_*` | `rp_contamination < 0.5`, `presence_ratio > 0.8`, `amplitude_cutoff < 0.1` | Thresholds for the `default_qc` unit label. |
| `curation_noise_strategy` | `bombcell+unitrefine` | How noise units are classified (Bombcell, UnitRefine). |
| `curation_unitrefine_*` | `SpikeInterface/UnitRefine_*` | Hugging Face models for noise/neural and SUA/MUA classification. |
| `nwb_ecephys_backend` | `zarr` | NWB backend: `zarr` or `hdf5`. |
| `nwb_ecephys_write_lfp` / `nwb_ecephys_write_raw` | `true` / `false` | Write the LFP / raw `ElectricalSeries` (raw data greatly increases the file size). |

A full example:

```bash
nextflow run main.nf -profile docker \
    --input samplesheet.csv \
    -output-dir results \
    --sorter kilosort4 \
    --preprocessing_split_groups false \
    --preprocessing_motion_preset nonrigid_fast_and_accurate \
    --nwb_ecephys_write_lfp false
```

## Compute resources

Each process has exactly one label, defined in [`conf/base.config`](../conf/base.config), which sets all of
its compute. Memory and time grow with the attempt number:

| Label | CPUs | Memory (x attempt) | Time (x attempt) | GPU | Processes |
| --- | --- | --- | --- | --- | --- |
| `process_single` | 1 | 8 GB | 12 h | no | `EPHYS_PROVENANCE`, `EPHYS_PLAN`, `EPHYS_METADATA`, `EPHYS_CURATION`, `EPHYS_VISUALIZATION`, `EPHYS_QUALITYCONTROL`, `EPHYS_QCCOLLECTOR` |
| `process_low` | 4 | 32 GB | 12 h | no | `NWB_UNITS`, `NWB_ECEPHYS` |
| `process_medium` | 8 | 64 GB | 12 h | no | `EPHYS_CONVERT` (SpikeGLX, Open Ephys, NWB) |
| `process_high` | 16 | 64 GB | 12 h | no | `EPHYS_PREPROCESSING`, `SPYKINGCIRCUS2_SPIKESORT`, `LUPIN_SPIKESORT`, `EPHYS_POSTPROCESSING`, `NWB_LFP` (one per row) |
| `process_gpu` | 8 | 30 GB | 24 h | 1 | `KILOSORT25_SPIKESORT`, `KILOSORT4_SPIKESORT`, `DARTSORT_SPIKESORT` |

The sizes come from a full-session run on AWS Batch (two 125-minute Neuropixels streams sorted with Kilosort4): each
step has the smallest label that holds its measured peak memory with room to spare. On AWS Batch, CPUs are a share (a
task may use idle cores of its instance) while memory is a hard limit, so memory decides which instance a task fits on.

- **GPU isolation**: only `process_gpu` tasks get access to a GPU (`--gpus` with Docker, `--nv` with
  Apptainer/Singularity, and `accelerator = 1`, which makes AWS Batch attach one GPU to the job). Before the task
  runs, an `nvidia-smi` check stops it if no GPU is visible (on the host locally, inside the container on AWS
  Batch; skipped where `nvidia-smi` is not installed).
  Tasks with the other labels start without GPU access.
- **Shared memory**: with Docker and on AWS Batch every task gets a 16 GB `/dev/shm` and `--memory-swappiness 20`
  (`containerOptions` in `conf/base.config`); SpikeInterface's multiprocessing needs more than Docker's 64 MB
  default. AWS Batch reads them from `containerOptions`, not `docker.runOptions`.
- **Retries**: every step turns its failure into an exit code (`bin/exit_codes.py`) that tells Nextflow whether a
  retry can help; retried tasks get more memory and time, up to 3 retries (`conf/base.config`):

  | Exit code | Meaning | What happens |
  | --- | --- | --- |
  | 137 | out of memory (the kernel's kill, or a Python `MemoryError`) | retried |
  | 130-145 (not 135) | killed by a signal, e.g. 143 time limit | retried |
  | 75 | transient S3 / network error (throttling, connection reset, 5xx) | retried; each S3 opening is first retried in the step itself, with backoff |
  | none (`Integer.MAX_VALUE`) | the whole container or host was killed (AWS Batch out-of-memory kill, Spot reclaim) | retried |
  | 104, 175-177 | (nf-core defaults) | retried |
  | 135 | bus error: `/dev/shm` too small | not retried |
  | 65 | bad input (e.g. not an AP stream, a stream or series that does not exist, no probe information) | not retried |
  | 1 | anything else (a bug) | not retried |
  | 125, or AWS Batch "CannotPullContainerError" | the container image cannot be pulled | the pipeline stops at once |

  A failure that is not retried lets the running tasks finish, then stops the pipeline. The task's `.command.err`
  ends with a one-line summary, e.g. `ERROR (out of memory, exit code 137): MemoryError: ...`. A sorting failure always
  fails its task. Steps that carry on when one recording fails still do so for genuine failures, but out-of-memory and
  S3 errors always fail the task, so a retry can fix them instead of leaving partial results.

Each step that runs parallel jobs gets its task's CPUs as `--n-jobs ${task.cpus}` and runs that many.

### Data movement on AWS Batch

On AWS Batch every task is a separate job and Nextflow copies its staged inputs from the S3 work directory into it.
The pipeline keeps that copying to what each task needs:

- **Zarr data is read in place, never staged.** The raw AIND streams, the converted streams, each job's analyzer and
  the LFP are passed to the steps by their location (an `s3://` URI on AWS Batch), and SpikeInterface reads only the
  chunks a step touches. Curation, visualization, QC and NWB units no longer copy whole analyzers.
- **SpikeGLX, Open Ephys and NWB data is copied once**, into the conversion task, and written as Zarr directly to
  `<outputDir>/raw` (`storeDir`), where every step and every published analyzer refer to it. A re-run finds it there
  and skips the conversion.
- **Small files are staged** (job descriptions, preprocessed recording descriptions, unit labels, data-process
  records), joined per job by `meta`. Only spike sorting and postprocessing receive the preprocessed traces, which
  they read in full.
- **Results are published as each task finishes** by the workflow outputs, not copied through a final collector;
  per-job steps run as soon as their job's inputs exist, and the session-level steps (AIND metadata, QC collection,
  NWB) receive only small files and the data they write.

## Custom configuration

Instead of editing `nextflow.config` or `conf/base.config`, put your own settings in a separate Nextflow config file
and pass it with `-c`. It is applied on top of the pipeline configuration, so it only needs your overrides:

```groovy
// site.config
process {
    withName: 'EPHYS_POSTPROCESSING' {      // one process
        memory = { 128.GB * task.attempt }
    }
    withLabel: 'process_gpu' {              // every process of a size
        memory = { 96.GB * task.attempt }
    }
}
```

```bash
nextflow run main.nf -profile apptainer -c site.config ...
```

Pipeline and step parameters can also be set in such a file (e.g. `params.sorter = 'spykingcircus2'`).

### Figpack

The visualization step can upload interactive visualizations to [Figpack](https://figpack.org/). Request an API key
on figpack.org and set:

```bash
export FIGPACK_API_KEY="your-api-key"
export FIGPACK_UPLOAD=1
# optional: your own bucket, created in the Buckets section of the Figpack web interface
export FIGPACK_BUCKET="your-bucket"
```

These variables are passed to the containers (Docker, Apptainer and Singularity `envWhitelist`).

### Container images

The five images are published as `ghcr.io/allenneuraldynamics/<image>:<tag>` and built from
`modules/local/<tool>/Dockerfile` and `environment.yml` (an exact package lock); see
[`modules/local/README.md`](../modules/local/README.md).

| Image | Folder | Used by |
| --- | --- | --- |
| `aind-ephys-pipeline-base` | `modules/local/ephys` | all `EPHYS_*` processes, `SPYKINGCIRCUS2_SPIKESORT`, `LUPIN_SPIKESORT` |
| `aind-ephys-spikesort-kilosort25` | `modules/local/kilosort25` | `KILOSORT25_SPIKESORT` |
| `aind-ephys-spikesort-kilosort4` | `modules/local/kilosort4` | `KILOSORT4_SPIKESORT` |
| `aind-ephys-spikesort-dartsort` | `modules/local/dartsort` | `DARTSORT_SPIKESORT` |
| `aind-ephys-pipeline-nwb` | `modules/local/nwb` | `NWB_ECEPHYS`, `NWB_UNITS` |

## Updating or customizing a step

Each step runs its script from `bin/`, called by name in its module. The module declares every input,
Nextflow stages it into the task directory under its own name (the session as `ecephys_session`), and the module
passes it to the script as an argument, e.g.

```bash
postprocessing.py \
    --session ecephys_session \
    --job job_1.json \
    --preprocessed preprocessed_<recording> preprocessed_<recording>.json \
    --binary binary_<recording>.json \
    --motion motion_<recording> \
    --spikesorted spikesorted_<recording> \
    --n-jobs 16 \
    --pipeline-url https://github.com/AllenNeuralDynamics/aind-ephys-pipeline-refactor \
    --use_motion_corrected 'false' \
    --sparsity.method 'radius' \
    --sparsity.radius_um '100' \
    ...
```

`--n-jobs` is the task's CPUs (`task.cpus`); `--pipeline-url` (`manifest.homePage`) is recorded as the code of the
step's processing metadata. The other flags are the step's parameters, one per `postprocessing_*` parameter:
the script parses each value (`null`, `true`/`false`, a number, otherwise text) and rebuilds the parameter
dictionary it uses. To add a parameter to a step, add it to `nextflow.config` and `nextflow_schema.json`, pass it
in the module (`--<key> '${params.<step>_<key>}'`) and read it in the script (`cli.add_argument("--<key>", ...)`).

The script writes its outputs into the task directory under their usual names (`postprocessed_<recording>.zarr`,
`data_process_postprocessing_<recording>.json`, ...), which the module declares as named outputs: one item per job with everything the
following steps read. Per-job steps carry a `meta` map (`id`: the recording, which names every published output;
`row`: the sample sheet row; `segment` and `shank`, null when not split; `row_jobs`: the row's number of jobs;
`status`: `ok`, or `skipped` when preprocessing or sorting skipped the job). The workflow decides by `meta.status`
(e.g. only successful sorts are published); a skipped job still goes through every step, whose scripts write
placeholder outputs for it.
The workflow keeps one lane per job, extended by each step's item (joined by `meta`), so each task receives only its
own recording's files.

To support another input format, add its reader to `bin/convert_to_zarr.py` and the format to
`assets/schema_input.json`, and add the packages the reader needs
to the images' `environment.yml` (base and NWB images, which read the raw data).

### Adding a spike sorter

A template repository for new sorters is available at
[aind-ephys-spikesort-template](https://github.com/AllenNeuralDynamics/aind-ephys-spikesort-template). To add one:

1. Create a repository from the template and copy its `run_capsule.py` to `bin/spikesort_newsorter.py`, with its
   inputs and parameters as arguments like the other sorter scripts (see above).
2. If the sorter needs packages that are not in an existing image, build and publish an image for it.
3. Add a module `modules/local/newsorter/spikesort/main.nf`, using an existing sorter module as a template
   (`process_gpu` label if it needs a GPU, otherwise the CPU label of its size, e.g. `process_high`).
4. Add a branch for it to the `SPIKESORT` subworkflow (`subworkflows/local/spikesort/main.nf`).
5. Register it: add `newsorter` to the allowed values of `sorter` in `nextflow_schema.json` and describe its
   parameters (`newsorter_*`) in a group of their own, added to `allOf`; add their defaults to `nextflow.config`
   and pass each of them in the module as a flag. Its label sets its CPUs and memory
   (`conf/base.config`); a size no label has needs a new label there.
6. Run it with `--sorter newsorter`.

## Troubleshooting

### `ERROR ~ Script compilation failed`

The pipeline targets Nextflow 25.10.4 and newer. It is written in the [strict syntax](https://docs.seqera.io/nextflow/strict-syntax)
and also parses with the default (v1) parser of Nextflow 25.10, so neither `NXF_SYNTAX_PARSER=v1` nor `=v2` is needed.
If you see this error, check that you are running the current version of the pipeline with Nextflow 25.10.4 or newer.

### `ERROR: <PROCESS> needs an NVIDIA GPU ... but none is visible`

A GPU sorter (Kilosort2.5, Kilosort4, DARTsort) ran on a host without a visible GPU. Use a GPU machine or choose
a CPU sorter (`--sorter spykingcircus2` or `--sorter lupin`).

### `OSError: Unable to synchronously open file`

This can happen with NWB HDF5 input on a filesystem that does not support file locking, such as NFS. Set the environment variable `HDF5_USE_FILE_LOCKING=FALSE`; it is passed to Apptainer and
Singularity containers.

### NUMBA cache issue: `RuntimeError: cannot cache function`

The curation step may fail because NUMBA cannot cache compiled functions where the Python environment is installed,
e.g. in a read-only Apptainer/Singularity image. Create a folder you can write to and point `NUMBA_CACHE_DIR` to it
(add `export NUMBA_CACHE_DIR=/path/to/your/cache/dir` to your `.bashrc` to make it persistent). The variable is
passed to Apptainer and Singularity containers.

### `OSError: Read-only file system`

The curation and visualization steps may fail for similar caching reasons. Bind your home directory into the
container with a config file of your own (use `singularity.runOptions` with `-profile singularity`):

```groovy
// my.config
apptainer.runOptions = "--bind \$HOME:\$HOME"
```

```bash
nextflow run main.nf -profile apptainer -c my.config ...
```

The permission errors above should not occur with the current containers, which do not run as root (see
[#103](https://github.com/AllenNeuralDynamics/aind-ephys-pipeline/pull/103) and
[#104](https://github.com/AllenNeuralDynamics/aind-ephys-pipeline/pull/104)).
