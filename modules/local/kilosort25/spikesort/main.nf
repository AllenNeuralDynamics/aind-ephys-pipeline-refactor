// Spike sorting with Kilosort 2.5 (aind-ephys-spikesort-kilosort25)
process KILOSORT25_SPIKESORT {
    tag 'spikesort-kilosort25'
    label 'process_gpu'

    input:
    tuple val(meta), path(preprocessed), path(binary), path(motion)

    output:
    tuple val(meta), path('spikesorted_*', arity: '1'), emit: spikesorted
    tuple val(meta), path('spikesortedmotion_*', arity: '0..*'), emit: motion
    tuple val(meta), path('data_process_spikesorting_*.json', arity: '0..*'), emit: data_process, topic: data_process   // gathered by EPHYS_METADATA

    script:
    def binary_arg = binary ? "--binary ${[binary].flatten().collect { f -> "'${f}'" }.join(' ')}" : ''
    """
    #!/usr/bin/env bash
    set -e

    echo "[${task.tag}] running spikesort_kilosort25.py..."
    spikesort_kilosort25.py \\
        --preprocessed ${[preprocessed].flatten().collect { f -> "'${f}'" }.join(' ')} \\
        ${binary_arg} \\
        --n-jobs ${task.cpus} \\
        --pipeline-url ${workflow.manifest.homePage} \\
        --job_kwargs.chunk_duration '${params.spikesorting.kilosort25.job_kwargs.chunk_duration}' \\
        --job_kwargs.progress_bar '${params.spikesorting.kilosort25.job_kwargs.progress_bar}' \\
        --skip_motion_correction '${params.spikesorting.kilosort25.skip_motion_correction}' \\
        --min_drift_channels '${params.spikesorting.kilosort25.min_drift_channels}' \\
        --raise_if_fails '${params.spikesorting.kilosort25.raise_if_fails}' \\
        --sorter.detect_threshold '${params.spikesorting.kilosort25.sorter.detect_threshold}' \\
        --sorter.projection_threshold ${params.spikesorting.kilosort25.sorter.projection_threshold?.join(' ') ?: 'null'} \\
        --sorter.preclust_threshold '${params.spikesorting.kilosort25.sorter.preclust_threshold}' \\
        --sorter.car '${params.spikesorting.kilosort25.sorter.car}' \\
        --sorter.minFR '${params.spikesorting.kilosort25.sorter.minFR}' \\
        --sorter.minfr_goodchannels '${params.spikesorting.kilosort25.sorter.minfr_goodchannels}' \\
        --sorter.nblocks '${params.spikesorting.kilosort25.sorter.nblocks}' \\
        --sorter.sig '${params.spikesorting.kilosort25.sorter.sig}' \\
        --sorter.freq_min '${params.spikesorting.kilosort25.sorter.freq_min}' \\
        --sorter.sigmaMask '${params.spikesorting.kilosort25.sorter.sigmaMask}' \\
        --sorter.nPCs '${params.spikesorting.kilosort25.sorter.nPCs}' \\
        --sorter.ntbuff '${params.spikesorting.kilosort25.sorter.ntbuff}' \\
        --sorter.nfilt_factor '${params.spikesorting.kilosort25.sorter.nfilt_factor}' \\
        --sorter.NT '${params.spikesorting.kilosort25.sorter.NT}' \\
        --sorter.AUCsplit '${params.spikesorting.kilosort25.sorter.AUCsplit}' \\
        --sorter.do_correction '${params.spikesorting.kilosort25.sorter.do_correction}' \\
        --sorter.wave_length '${params.spikesorting.kilosort25.sorter.wave_length}' \\
        --sorter.keep_good_only '${params.spikesorting.kilosort25.sorter.keep_good_only}' \\
        --sorter.skip_kilosort_preprocessing '${params.spikesorting.kilosort25.sorter.skip_kilosort_preprocessing}' \\
        --sorter.scaleproc '${params.spikesorting.kilosort25.sorter.scaleproc}' \\
        --sorter.save_rez_to_mat '${params.spikesorting.kilosort25.sorter.save_rez_to_mat}' \\
        --sorter.delete_tmp_files ${params.spikesorting.kilosort25.sorter.delete_tmp_files?.join(' ') ?: 'null'} \\
        --sorter.delete_recording_dat '${params.spikesorting.kilosort25.sorter.delete_recording_dat}'

    echo "[${task.tag}] completed!"
    """

    stub:
    """
    mkdir "spikesorted_${meta.id}"
    touch "data_process_spikesorting_${meta.id}.json"
    """
}
