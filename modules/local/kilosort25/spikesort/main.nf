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
        --skip_motion_correction '${params.kilosort25_skip_motion_correction}' \\
        --min_drift_channels '${params.kilosort25_min_drift_channels}' \\
        --sorter.detect_threshold '${params.kilosort25_detect_threshold}' \\
        --sorter.projection_threshold ${params.kilosort25_projection_threshold?.join(' ') ?: 'null'} \\
        --sorter.preclust_threshold '${params.kilosort25_preclust_threshold}' \\
        --sorter.car '${params.kilosort25_car}' \\
        --sorter.minFR '${params.kilosort25_minFR}' \\
        --sorter.minfr_goodchannels '${params.kilosort25_minfr_goodchannels}' \\
        --sorter.nblocks '${params.kilosort25_nblocks}' \\
        --sorter.sig '${params.kilosort25_sig}' \\
        --sorter.freq_min '${params.kilosort25_freq_min}' \\
        --sorter.sigmaMask '${params.kilosort25_sigmaMask}' \\
        --sorter.nPCs '${params.kilosort25_nPCs}' \\
        --sorter.ntbuff '${params.kilosort25_ntbuff}' \\
        --sorter.nfilt_factor '${params.kilosort25_nfilt_factor}' \\
        --sorter.NT '${params.kilosort25_NT}' \\
        --sorter.AUCsplit '${params.kilosort25_AUCsplit}' \\
        --sorter.do_correction '${params.kilosort25_do_correction}' \\
        --sorter.wave_length '${params.kilosort25_wave_length}' \\
        --sorter.keep_good_only '${params.kilosort25_keep_good_only}' \\
        --sorter.skip_kilosort_preprocessing '${params.kilosort25_skip_kilosort_preprocessing}' \\
        --sorter.scaleproc '${params.kilosort25_scaleproc}' \\
        --sorter.save_rez_to_mat '${params.kilosort25_save_rez_to_mat}' \\
        --sorter.delete_tmp_files ${params.kilosort25_delete_tmp_files?.join(' ') ?: 'null'} \\
        --sorter.delete_recording_dat '${params.kilosort25_delete_recording_dat}'

    echo "[${task.tag}] completed!"
    """

    stub:
    """
    mkdir "spikesorted_${meta.id}"
    touch "data_process_spikesorting_${meta.id}.json"
    """
}
