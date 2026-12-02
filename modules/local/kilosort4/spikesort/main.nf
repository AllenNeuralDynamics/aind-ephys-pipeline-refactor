// Spike sorting with Kilosort 4 (aind-ephys-spikesort-kilosort4)
process KILOSORT4_SPIKESORT {
    tag 'spikesort-kilosort4'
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

    echo "[${task.tag}] running spikesort_kilosort4.py..."
    spikesort_kilosort4.py \\
        --preprocessed ${[preprocessed].flatten().collect { f -> "'${f}'" }.join(' ')} \\
        ${binary_arg} \\
        --n-jobs ${task.cpus} \\
        --pipeline-url ${workflow.manifest.homePage} \\
        --skip_motion_correction '${params.kilosort4_skip_motion_correction}' \\
        --min_drift_channels '${params.kilosort4_min_drift_channels}' \\
        --sorter.batch_size '${params.kilosort4_batch_size}' \\
        --sorter.nblocks '${params.kilosort4_nblocks}' \\
        --sorter.Th_universal '${params.kilosort4_Th_universal}' \\
        --sorter.Th_learned '${params.kilosort4_Th_learned}' \\
        --sorter.do_CAR '${params.kilosort4_do_CAR}' \\
        --sorter.invert_sign '${params.kilosort4_invert_sign}' \\
        --sorter.nt '${params.kilosort4_nt}' \\
        --sorter.shift '${params.kilosort4_shift}' \\
        --sorter.scale '${params.kilosort4_scale}' \\
        --sorter.artifact_threshold '${params.kilosort4_artifact_threshold}' \\
        --sorter.nskip '${params.kilosort4_nskip}' \\
        --sorter.whitening_range '${params.kilosort4_whitening_range}' \\
        --sorter.highpass_cutoff '${params.kilosort4_highpass_cutoff}' \\
        --sorter.binning_depth '${params.kilosort4_binning_depth}' \\
        --sorter.sig_interp '${params.kilosort4_sig_interp}' \\
        --sorter.drift_smoothing ${params.kilosort4_drift_smoothing?.join(' ') ?: 'null'} \\
        --sorter.nt0min '${params.kilosort4_nt0min}' \\
        --sorter.dmin '${params.kilosort4_dmin}' \\
        --sorter.dminx '${params.kilosort4_dminx}' \\
        --sorter.min_template_size '${params.kilosort4_min_template_size}' \\
        --sorter.template_sizes '${params.kilosort4_template_sizes}' \\
        --sorter.nearest_chans '${params.kilosort4_nearest_chans}' \\
        --sorter.nearest_templates '${params.kilosort4_nearest_templates}' \\
        --sorter.max_channel_distance '${params.kilosort4_max_channel_distance}' \\
        --sorter.templates_from_data '${params.kilosort4_templates_from_data}' \\
        --sorter.n_templates '${params.kilosort4_n_templates}' \\
        --sorter.n_pcs '${params.kilosort4_n_pcs}' \\
        --sorter.Th_single_ch '${params.kilosort4_Th_single_ch}' \\
        --sorter.acg_threshold '${params.kilosort4_acg_threshold}' \\
        --sorter.ccg_threshold '${params.kilosort4_ccg_threshold}' \\
        --sorter.cluster_downsampling '${params.kilosort4_cluster_downsampling}' \\
        --sorter.x_centers '${params.kilosort4_x_centers}' \\
        --sorter.duplicate_spike_ms '${params.kilosort4_duplicate_spike_ms}' \\
        --sorter.save_preprocessed_copy '${params.kilosort4_save_preprocessed_copy}' \\
        --sorter.torch_device '${params.kilosort4_torch_device}' \\
        --sorter.bad_channels '${params.kilosort4_bad_channels}' \\
        --sorter.clear_cache '${params.kilosort4_clear_cache}' \\
        --sorter.save_extra_vars '${params.kilosort4_save_extra_vars}' \\
        --sorter.do_correction '${params.kilosort4_do_correction}' \\
        --sorter.keep_good_only '${params.kilosort4_keep_good_only}' \\
        --sorter.skip_kilosort_preprocessing '${params.kilosort4_skip_kilosort_preprocessing}' \\
        --sorter.use_binary_file '${params.kilosort4_use_binary_file}' \\
        --sorter.delete_recording_dat '${params.kilosort4_delete_recording_dat}'

    echo "[${task.tag}] completed!"
    """

    stub:
    """
    mkdir "spikesorted_${meta.id}"
    touch "data_process_spikesorting_${meta.id}.json"
    """
}
