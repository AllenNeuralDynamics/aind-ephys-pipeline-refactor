//
// AIND ephys pipeline: [conversion ->] job planning (split per segment and shank) -> per shank, in parallel:
// preprocessing -> spike sorting -> postprocessing -> curation -> visualization -> QC, each job's results published
// as they are ready; per row: the LFP; then the session-level AIND metadata, QC collection, NWB export
//
// Data movement: Zarr data (raw streams, analyzers, LFP) is read in place by URI, never staged; small files (JSON,
// CSV) are staged; results are published by the workflow outputs (main.nf) as each task finishes
//
include { EPHYS_CONVERT          } from '../modules/local/ephys/convert'
include { EPHYS_PLAN             } from '../modules/local/ephys/plan'
include { EPHYS_PREPROCESSING    } from '../modules/local/ephys/preprocessing'
include { EPHYS_POSTPROCESSING   } from '../modules/local/ephys/postprocessing'
include { EPHYS_CURATION         } from '../modules/local/ephys/curation'
include { EPHYS_VISUALIZATION    } from '../modules/local/ephys/visualization'
include { EPHYS_METADATA         } from '../modules/local/ephys/metadata'
include { EPHYS_QUALITYCONTROL   } from '../modules/local/ephys/qualitycontrol'
include { EPHYS_QCCOLLECTOR      } from '../modules/local/ephys/qccollector'
include { EPHYS_PROVENANCE       } from '../modules/local/ephys/provenance'
include { NWB_LFP                } from '../modules/local/nwb/lfp'
include { NWB_ECEPHYS            } from '../modules/local/nwb/ecephys'
include { NWB_UNITS              } from '../modules/local/nwb/units'
include { SPIKESORT              } from '../subworkflows/local/spikesort'

workflow AIND_EPHYS {

    take:
    samplesheet     // list: [ meta [id], format, path, stream, start, end ], one per sample sheet row

    main:
    // results: outputDir (nextflow.config); when nothing sets it, it is a folder named "null"
    if( workflow.outputDir.name == 'null' ) {
        error "No results directory: set RESULTS_PATH or pass -output-dir <dir>"
    }
    // the rows: one format and one session per run, each stream once; empty start/end = whole recording
    def rows = samplesheet.collect { meta, format, path, stream, start, end ->
        [ meta, format, path.toString().replaceAll('/+$', ''), stream ?: null, start ?: null, end ?: null ]
    }
    def formats = rows.collect { row -> row[1] }.unique()
    if( formats.size() != 1 ) {
        error "All sample sheet rows must have the same format, found: ${formats.join(', ')}"
    }
    def format = formats[0]
    // the session: AIND, the folder above ecephys_compressed/; otherwise the data folder or NWB file itself
    def sessions = rows.collect { row ->
        format == 'aind' ? row[2].replaceFirst(~'/(ecephys/)?ecephys_compressed/[^/]+$', '') : row[2]
    }.unique()
    if( sessions.size() != 1 ) {
        error "All sample sheet rows must come from one session, found: ${sessions.join(', ')}"
    }
    def session = sessions[0]
    def streams = rows.collect { row -> format == 'aind' ? row[2].tokenize('/').last() : row[3] }
    def repeated = streams.findAll { stream -> streams.count(stream) > 1 }.unique()
    if( repeated ) {
        error "Each stream can appear only once in the sample sheet: ${repeated.join(', ')}"
    }
    def reversed = rows.findAll { row -> row[4] != null && row[5] != null && row[4] >= row[5] }
    if( reversed ) {
        error "start must be before end: ${reversed.collect { row -> row[0].id }.join(', ')}"
    }
    // the session name when there is no data_description.json: the session folder name, or the NWB file name
    def session_name = session.tokenize('/').last().replaceFirst(~'\\.nwb$', '')
    println "SESSION: ${session} (${format}, ${rows.size()} streams)"
    println "OUTPUT DIR: ${workflow.outputDir}"
    println "SORTER: ${params.sorter}"

    // Provenance: pipeline version, command line and the parameters of the run
    def provenance = [
        pipeline_url: workflow.manifest.homePage,
        pipeline_version: workflow.manifest.version,
        sorter: params.sorter,
        command_line: workflow.commandLine,
        parameters: params
    ]
    EPHYS_PROVENANCE ( groovy.json.JsonOutput.toJson(provenance) )

    // Only the session's metadata files are staged (data_description.json, subject.json, ...): required for AIND,
    // optional (any *.json next to the data) for the other formats
    def metadata_folder = format == 'nwb' ? session.replaceFirst(~'/[^/]+$', '') : session
    def ch_session = format == 'aind'
        ? channel.fromPath("${session}/*.json", checkIfExists: true).collect()
        : ( metadata_folder.startsWith('http') ? channel.value([]) : channel.fromPath("${metadata_folder}/*.json").collect().ifEmpty([]) )

    // The rows' streams as Zarr read in place: AIND streams directly; SpikeGLX, Open Ephys and NWB rows converted once
    // (sliced to the interval) to a Zarr in the work directory, passed on as its URI so it is never staged again
    def ch_streams
    if( format == 'aind' ) {
        ch_streams = channel.fromList(rows).map { meta, fmt, path, _stream, start, end ->
            [ meta, fmt, path, null, session_name, start, end ]
        }
    }
    else {
        EPHYS_CONVERT (
            channel.fromList(rows).map { meta, fmt, path, stream, start, end -> [ meta, fmt, file(path), stream, start, end ] }
        )
        ch_streams = EPHYS_CONVERT.out.zarr.map { meta, ap, lfp ->
            [ meta, format, ap.toUriString(), lfp ? lfp[0].toUriString() : null, session_name, null, null ]
        }
    }

    // Job planning (one task per row): opens the stream, splits it per recording segment and shank (job_<recording>.json)
    EPHYS_PLAN ( ch_streams, ch_session )
    // one item per job, so every following step runs per shank. meta: id (the recording, which names every output),
    // row (the sample sheet row), segment and shank (null when not split) and row_jobs (the row's number of jobs)
    def ch_jobs = EPHYS_PLAN.out.jobs.flatMap { row, jobs ->
        def row_jobs = [jobs].flatten()
        row_jobs.collect { job -> [ jobMeta( row, job, row_jobs.size() ), job ] }
    }

    // Preprocessing (one task per job): its outputs are the job's own, keyed by the job's meta
    EPHYS_PREPROCESSING ( ch_jobs, ch_session )
    // every part's job file, for the steps that run once per session (results collector, NWB)
    def ch_all_jobs = ch_jobs.map { _meta, job -> job }.collect()

    // Each job's lane: one item per job, extended by each step's outputs (one join per step). A step's status
    // ('ok' / 'skipped') goes into meta.status, which the workflow decides by (e.g. what to publish); a skipped job
    // still goes through every step, whose scripts write placeholder outputs for it.
    //   [ meta, job, preprocessed, binary, motion, preprocessedviz, preprocessing data process ]
    def ch_preprocessed = ch_jobs
        .join( EPHYS_PREPROCESSING.out.recording, failOnMismatch: true, failOnDuplicate: true )
        .map { meta, job, preprocessed, binary, motion, viz, pre_dp, status ->
            [ meta + [ status: status ], job, preprocessed, binary, motion, viz, pre_dp ]
        }

    // Spike sorting with the selected sorter (one task per job)
    SPIKESORT (
        params.sorter,
        ch_preprocessed.map { meta, _job, preprocessed, binary, motion, _viz, _pre_dp -> [ meta, preprocessed, binary, motion ] }
    )
    //   ... + [ spikesorted, spikesorted motion, sorting data process ]; meta.status: the sorting's
    def ch_sorted = ch_preprocessed
        .join( SPIKESORT.out.sorted, failOnMismatch: true, failOnDuplicate: true )
        .map { meta, job, preprocessed, binary, motion, viz, pre_dp, spikesorted, sorted_motion, sort_dp, status ->
            [ meta + [ status: status ], job, preprocessed, binary, motion, viz, pre_dp, spikesorted, sorted_motion, sort_dp ]
        }

    // Postprocessing (one task per job)
    EPHYS_POSTPROCESSING (
        ch_sorted.map { meta, job, preprocessed, binary, motion, _viz, _pre_dp, spikesorted, _sorted_motion, _sort_dp ->
            [ meta, job, preprocessed, binary, motion, spikesorted ]
        },
        ch_session
    )

    // Each job's analyzer, passed on by its location (S3 URI on AWS Batch): the following steps read only the arrays
    // they use instead of staging the whole analyzer
    def ch_analyzer = EPHYS_POSTPROCESSING.out.postprocessed.map { meta, analyzer -> [ meta, analyzer.toUriString() ] }

    // Curation (one task per job): unit labels and the curated sorting
    EPHYS_CURATION ( ch_analyzer )
    //   ... + [ analyzer location, unit labels, curation, curated sorting ]
    def ch_curated = ch_sorted
        .join( ch_analyzer, failOnMismatch: true, failOnDuplicate: true )
        .join( EPHYS_CURATION.out.curated, failOnMismatch: true, failOnDuplicate: true )

    // Visualization (one task per job). Visualization and QC get only the preprocessed recording's description
    // (lazy, refers to the raw data), not the preprocessed traces folder.
    EPHYS_VISUALIZATION (
        ch_curated.map { meta, job, preprocessed, _binary, motion, viz, _pre_dp, _spikesorted, _sorted_motion, sort_dp, analyzer, unit_labels, _curation, _curated ->
            [ meta, job, descriptionOf( preprocessed ), viz, motion, analyzer, unit_labels, sort_dp ]
        },
        ch_session
    )

    // Quality control (one task per job): starts as soon as this job's steps are done, from its own outputs
    EPHYS_QUALITYCONTROL (
        ch_curated
            .join( EPHYS_VISUALIZATION.out.visualization, failOnMismatch: true, failOnDuplicate: true )
            .map { meta, job, preprocessed, _binary, motion, _viz, pre_dp, _spikesorted, sorted_motion, _sort_dp, analyzer, unit_labels, curation, _curated, visualization ->
                [ meta, job, descriptionOf( preprocessed ), motion, analyzer, sorted_motion, curation, unit_labels, visualization, pre_dp ]
            },
        ch_session
    )

    // Session-level AIND metadata, from small JSON files only: every step's data process (the data_process topic),
    // the visualization links, the job files and the session metadata
    EPHYS_METADATA (
        ch_session,
        ch_all_jobs,
        channel.topic('data_process').flatMap { _meta, files -> [files].flatten() }.collect().ifEmpty([]),
        EPHYS_VISUALIZATION.out.visualization.flatMap { _meta, files -> [files].flatten() }.collect().ifEmpty([])
    )

    // Quality control collection: one quality_control.json
    EPHYS_QCCOLLECTOR (
        EPHYS_QUALITYCONTROL.out.json.collect(),
        EPHYS_QUALITYCONTROL.out.figures.collect()
    )

    // NWB: the LFP per row in parallel (alongside sorting), one NWB file per block/segment, then the units added from
    // each job's analyzer (read in place) and curation labels
    def ch_lfp = channel.value([])
    if( params.nwb_ecephys_write_lfp ) {
        // the row's jobs, gathered as soon as all of them are planned
        NWB_LFP (
            ch_jobs
                .map { meta, job -> [ groupKey( meta.row, meta.row_jobs ), job ] }
                .groupTuple()
                .map { row, jobs -> [ [ id: row.toString() ], jobs.sort { f -> f.name } ] }
        )
        ch_lfp = NWB_LFP.out.lfp.flatMap { _meta, zarrs -> [zarrs].flatten() }.map { zarr -> zarr.toUriString() }.collect()
    }
    NWB_ECEPHYS ( ch_session, ch_all_jobs, ch_lfp )
    NWB_UNITS (
        ch_session,
        ch_all_jobs,
        // the analyzers of the jobs that were sorted (a skipped job has a placeholder instead)
        ch_analyzer.filter { meta, _analyzer -> meta.status == 'ok' }.map { _meta, analyzer -> analyzer }.collect().ifEmpty([]),
        EPHYS_CURATION.out.curated.flatMap { _meta, unit_labels, _curation, _curated -> [unit_labels].flatten() }.collect().ifEmpty([]),
        NWB_ECEPHYS.out.nwb.flatten().collect()
    )

    emit:
    // published by main.nf into outputDir, each job's files as soon as they exist (converted streams are already in
    // <outputDir>/raw, written there by EPHYS_CONVERT's storeDir)
    preprocessed      = EPHYS_PREPROCESSING.out.recording.flatMap { meta, preprocessed, _binary, _motion, _viz, _pre_dp, _status ->
        descriptionOf( preprocessed ).collect { f -> [ meta, f ] }
    }
    motion            = EPHYS_PREPROCESSING.out.recording.flatMap { meta, _preprocessed, _binary, motion, _viz, _pre_dp, _status ->
        [motion].flatten().collect { f -> [ meta, f ] }
    }
    spikesorted       = SPIKESORT.out.sorted   // successful sorts only
        .filter { _meta, _sorted, _sorted_motion, _sort_dp, status -> status == 'ok' }
        .map { meta, sorted, _sorted_motion, _sort_dp, _status -> [ meta, sorted ] }
    spikesorted_motion = SPIKESORT.out.sorted.flatMap { meta, _sorted, sorted_motion, _sort_dp, _status ->
        [sorted_motion].flatten().collect { f -> [ meta, f ] }
    }
    postprocessed     = EPHYS_POSTPROCESSING.out.postprocessed
    curated           = EPHYS_CURATION.out.curated.flatMap { meta, _unit_labels, _curation, curated ->
        [curated].flatten().collect { f -> [ meta, f ] }
    }
    results           = EPHYS_PROVENANCE.out.provenance
        .mix( EPHYS_METADATA.out.metadata, EPHYS_QCCOLLECTOR.out.json, EPHYS_QCCOLLECTOR.out.figures )
        .flatten()   // one file (or the quality_control folder) per item, each published to its own name
    nwb               = NWB_UNITS.out.nwb.mix( NWB_UNITS.out.error )
}

//
// The preprocessed recording's description only (preprocessed_<recording>.json / .pkl), without its traces folder
//
def descriptionOf(preprocessed) {
    return [preprocessed].flatten().findAll { f -> f.name.endsWith('.json') || f.name.endsWith('.pkl') }
}

//
// A job's meta, from its job_<recording>.json: <recording> is <stream>_recording[<segment>][_group<shank>]
// (bin/recording_jobs.py)
//
def jobMeta(row, job, int row_jobs) {
    def recording = job.name.replaceFirst(~'^job_', '').replaceFirst(~'\\.json$', '')
    def parts = recording.tokenize('_')
    def shank = parts.last().startsWith('group') ? parts.last().substring(5) : null
    def segment = parts.findAll { part -> part.startsWith('recording') }.last().substring(9)
    return [ id: recording, row: row.id, segment: segment ?: null, shank: shank, row_jobs: row_jobs ]
}
