// Spike sorting with DARTsort (aind-ephys-spikesort-dartsort)
process DARTSORT_SPIKESORT {
    tag 'spikesort-dartsort'
    label 'process_gpu'

    input:
    tuple val(meta), path(preprocessed), path(binary), path(motion)

    output:
    tuple val(meta), path('spikesorted_*', arity: '1'), emit: spikesorted
    tuple val(meta), path('spikesortedmotion_*', arity: '0..*'), emit: motion
    tuple val(meta), path('data_process_spikesorting_*.json', arity: '0..*'), emit: data_process, topic: data_process   // gathered by EPHYS_METADATA

    script:
    def binary_arg = binary ? "--binary ${[binary].flatten().collect { f -> "'${f}'" }.join(' ')}" : ''
    def motion_arg = motion ? "--motion ${[motion].flatten().collect { f -> "'${f}'" }.join(' ')}" : ''
    """
    #!/usr/bin/env bash
    set -e

    echo "[${task.tag}] running spikesort_dartsort.py..."
    spikesort_dartsort.py \\
        --preprocessed ${[preprocessed].flatten().collect { f -> "'${f}'" }.join(' ')} \\
        ${binary_arg} \\
        ${motion_arg} \\
        --n-jobs ${task.cpus} \\
        --pipeline-url ${workflow.manifest.homePage} \\
        --job_kwargs.chunk_duration '${params.spikesorting.dartsort.job_kwargs.chunk_duration}' \\
        --job_kwargs.progress_bar '${params.spikesorting.dartsort.job_kwargs.progress_bar}' \\
        --sorter.do_motion_estimation '${params.spikesorting.dartsort.sorter.do_motion_estimation}' \\
        --sorter.already_preprocessed '${params.spikesorting.dartsort.sorter.already_preprocessed}' \\
        --sorter.preprocessing '${params.spikesorting.dartsort.sorter.preprocessing}' \\
        --sorter.preprocessing_dtype '${params.spikesorting.dartsort.sorter.preprocessing_dtype}' \\
        --sorter.subsampling_spikes_per_channel '${params.spikesorting.dartsort.sorter.subsampling_spikes_per_channel}' \\
        --sorter.matching_iterations '${params.spikesorting.dartsort.sorter.matching_iterations}' \\
        --sorter.dredge_only '${params.spikesorting.dartsort.sorter.dredge_only}' \\
        --sorter.n_jobs_cpu '${params.spikesorting.dartsort.sorter.n_jobs_cpu}' \\
        --sorter.n_jobs_gpu '${params.spikesorting.dartsort.sorter.n_jobs_gpu}' \\
        --sorter.motion_n_jobs_gpu '${params.spikesorting.dartsort.sorter.motion_n_jobs_gpu}' \\
        --sorter.n_jobs_small_gpu '${params.spikesorting.dartsort.sorter.n_jobs_small_gpu}' \\
        --sorter.device '${params.spikesorting.dartsort.sorter.device}' \\
        --sorter.executor '${params.spikesorting.dartsort.sorter.executor}' \\
        --sorter.chunk_length_samples '${params.spikesorting.dartsort.sorter.chunk_length_samples}' \\
        --sorter.work_in_tmpdir '${params.spikesorting.dartsort.sorter.work_in_tmpdir}' \\
        --sorter.copy_recording_to_tmpdir '${params.spikesorting.dartsort.sorter.copy_recording_to_tmpdir}' \\
        --sorter.workdir_copier '${params.spikesorting.dartsort.sorter.workdir_copier}' \\
        --sorter.workdir_follow_symlinks '${params.spikesorting.dartsort.sorter.workdir_follow_symlinks}' \\
        --sorter.tmpdir_parent '${params.spikesorting.dartsort.sorter.tmpdir_parent}' \\
        --sorter.save_intermediates '${params.spikesorting.dartsort.sorter.save_intermediates}' \\
        --sorter.save_final_features '${params.spikesorting.dartsort.sorter.save_final_features}' \\
        --sorter.ms_before '${params.spikesorting.dartsort.sorter.ms_before}' \\
        --sorter.ms_after '${params.spikesorting.dartsort.sorter.ms_after}' \\
        --sorter.alignment_ms '${params.spikesorting.dartsort.sorter.alignment_ms}' \\
        --sorter.deduplication_ms '${params.spikesorting.dartsort.sorter.deduplication_ms}' \\
        --sorter.peak_sign '${params.spikesorting.dartsort.sorter.peak_sign}' \\
        --sorter.voltage_threshold '${params.spikesorting.dartsort.sorter.voltage_threshold}' \\
        --sorter.motion_voltage_threshold '${params.spikesorting.dartsort.sorter.motion_voltage_threshold}' \\
        --sorter.temporal_pca_rank '${params.spikesorting.dartsort.sorter.temporal_pca_rank}' \\
        --sorter.feature_ms_before '${params.spikesorting.dartsort.sorter.feature_ms_before}' \\
        --sorter.feature_ms_after '${params.spikesorting.dartsort.sorter.feature_ms_after}' \\
        --sorter.subtraction_radius_um '${params.spikesorting.dartsort.sorter.subtraction_radius_um}' \\
        --sorter.deduplication_radius_um '${params.spikesorting.dartsort.sorter.deduplication_radius_um}' \\
        --sorter.featurization_radius_um '${params.spikesorting.dartsort.sorter.featurization_radius_um}' \\
        --sorter.fit_radius_um '${params.spikesorting.dartsort.sorter.fit_radius_um}' \\
        --sorter.localization_radius_um '${params.spikesorting.dartsort.sorter.localization_radius_um}' \\
        --sorter.nn_denoiser_class_name '${params.spikesorting.dartsort.sorter.nn_denoiser_class_name}' \\
        --sorter.nn_denoiser_pretrained_path '${params.spikesorting.dartsort.sorter.nn_denoiser_pretrained_path}' \\
        --sorter.amplitude_scaling_stddev '${params.spikesorting.dartsort.sorter.amplitude_scaling_stddev}' \\
        --sorter.amplitude_scaling_boundary '${params.spikesorting.dartsort.sorter.amplitude_scaling_boundary}' \\
        --sorter.temporal_upsamples '${params.spikesorting.dartsort.sorter.temporal_upsamples}' \\
        --sorter.rigid '${params.spikesorting.dartsort.sorter.rigid}' \\
        --sorter.probe_boundary_padding_um '${params.spikesorting.dartsort.sorter.probe_boundary_padding_um}' \\
        --sorter.spatial_bin_length_um '${params.spikesorting.dartsort.sorter.spatial_bin_length_um}' \\
        --sorter.temporal_bin_length_s '${params.spikesorting.dartsort.sorter.temporal_bin_length_s}' \\
        --sorter.smoothing_um '${params.spikesorting.dartsort.sorter.smoothing_um}' \\
        --sorter.smoothing_s '${params.spikesorting.dartsort.sorter.smoothing_s}' \\
        --sorter.window_step_um '${params.spikesorting.dartsort.sorter.window_step_um}' \\
        --sorter.window_scale_um '${params.spikesorting.dartsort.sorter.window_scale_um}' \\
        --sorter.window_margin_um '${params.spikesorting.dartsort.sorter.window_margin_um}' \\
        --sorter.max_dt_s '${params.spikesorting.dartsort.sorter.max_dt_s}' \\
        --sorter.max_disp_um '${params.spikesorting.dartsort.sorter.max_disp_um}' \\
        --sorter.correlation_threshold '${params.spikesorting.dartsort.sorter.correlation_threshold}' \\
        --sorter.min_amplitude '${params.spikesorting.dartsort.sorter.min_amplitude}' \\
        --sorter.speed_limit_um_per_s '${params.spikesorting.dartsort.sorter.speed_limit_um_per_s}' \\
        --sorter.max_dist_from_median_um '${params.spikesorting.dartsort.sorter.max_dist_from_median_um}' \\
        --sorter.median_neighborhood_bins '${params.spikesorting.dartsort.sorter.median_neighborhood_bins}' \\
        --sorter.motion_batching_mode '${params.spikesorting.dartsort.sorter.motion_batching_mode}' \\
        --sorter.motion_chunk_len_s '${params.spikesorting.dartsort.sorter.motion_chunk_len_s}' \\
        --sorter.fit_matching_models_only '${params.spikesorting.dartsort.sorter.fit_matching_models_only}' \\
        --sorter.save_full_final_residual '${params.spikesorting.dartsort.sorter.save_full_final_residual}'

    echo "[${task.tag}] completed!"
    """

    stub:
    """
    mkdir "spikesorted_${meta.id}"
    touch "data_process_spikesorting_${meta.id}.json"
    """
}
