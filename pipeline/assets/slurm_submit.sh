#!/bin/bash
# Runs the pipeline on a SLURM cluster: submit with `sbatch slurm_submit.sh`. This job runs Nextflow, which submits
# every step as its own SLURM job (the slurm profile of nextflow.config, with Apptainer). Edit the values below.
#SBATCH --nodes=1
#SBATCH --ntasks-per-node=1
#SBATCH --mem=4GB
#SBATCH --partition={your-partition}
#SBATCH --time=48:00:00

# make nextflow (>= 25.10.4) and apptainer available, e.g. a conda environment with nextflow installed
conda activate env_nf

PIPELINE_PATH="path-to-your-cloned-repo"
SAMPLESHEET="path-to-samplesheet.csv"     # or replace --input below with --input_url <session>
RESULTS_PATH="path-to-results-folder"
WORKDIR="path-to-workdir-folder"

# the steps' queues (partitions): SLURM_QUEUE (unset: the cluster's default) and SLURM_GPU_QUEUE for the GPU sorters
# (default: SLURM_QUEUE)
export SLURM_QUEUE="{your-partition}"
export SLURM_GPU_QUEUE="{your-gpu-partition}"

# site settings (e.g. clusterOptions, singularity instead of apptainer) go in an optional extra config
EXTRA_CONFIG=()
if [ -f "$PIPELINE_PATH/pipeline/slurm_custom.config" ]; then
    EXTRA_CONFIG=(-c "$PIPELINE_PATH/pipeline/slurm_custom.config")
fi

nextflow \
    -log "$RESULTS_PATH/nextflow/nextflow.log" \
    run "$PIPELINE_PATH/pipeline/main.nf" \
    -profile slurm "${EXTRA_CONFIG[@]}" \
    -work-dir "$WORKDIR" \
    --input "$SAMPLESHEET" \
    --outdir "$RESULTS_PATH"
    # more parameters here, e.g. --spikesorting.sorter kilosort4, or -params-file my_params.json; -resume to restart
