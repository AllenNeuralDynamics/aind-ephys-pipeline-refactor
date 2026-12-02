//
// AIND ephys pipeline: [conversion ->] preprocessing (split per segment and shank) -> per shank, in parallel:
// spike sorting -> postprocessing -> curation -> visualization -> QC; then results collection, NWB export, provenance
//
include { EPHYS_CONVERT          } from '../modules/local/ephys/convert'
include { EPHYS_PREPROCESSING    } from '../modules/local/ephys/preprocessing'
include { EPHYS_POSTPROCESSING   } from '../modules/local/ephys/postprocessing'
include { EPHYS_CURATION         } from '../modules/local/ephys/curation'
include { EPHYS_VISUALIZATION    } from '../modules/local/ephys/visualization'
include { EPHYS_RESULTSCOLLECTOR } from '../modules/local/ephys/resultscollector'
include { EPHYS_QUALITYCONTROL   } from '../modules/local/ephys/qualitycontrol'
include { EPHYS_QCCOLLECTOR      } from '../modules/local/ephys/qccollector'
include { EPHYS_PROVENANCE       } from '../modules/local/ephys/provenance'
include { NWB_ECEPHYS            } from '../modules/local/nwb/ecephys'
include { NWB_UNITS              } from '../modules/local/nwb/units'
include { SPIKESORT              } from '../subworkflows/local/spikesort'

workflow AIND_EPHYS {

    take:
    samplesheet     // list: [ meta [id], format, path, stream, start, end ], one per sample sheet row

    main:
    // results: outputDir (RESULTS_PATH, or -output-dir); unset RESULTS_PATH makes it a folder named "null"
    if( !System.getenv('RESULTS_PATH') && workflow.outputDir.name == 'null' ) {
        error "No results directory: set the RESULTS_PATH environment variable or pass -output-dir <dir>"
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

    // Preprocessing (one task per row): opens the stream, splits it per recording segment and shank, preprocesses
    // each part. Its outputs are re-keyed per part (meta [id: <recording>]) so every following step runs per shank.
    EPHYS_PREPROCESSING ( ch_streams, ch_session )
    def pre = EPHYS_PREPROCESSING.out
    def ch_jobs          = byRecording( pre.jobs, pre.jobs, 'job_' )
    def ch_preprocessed  = byRecording( pre.jobs, pre.preprocessed, 'preprocessed_' )
    def ch_binary        = byRecording( pre.jobs, pre.binary, 'binary_' )
    def ch_motion        = byRecording( pre.jobs, pre.motion, 'motion_' )
    def ch_viz           = byRecording( pre.jobs, pre.viz, 'preprocessedviz_' )
    def ch_pre_process   = byRecording( pre.jobs, pre.data_process, 'data_process_preprocessing_' )
    // every part's job file, for the steps that run once per session (results collector, NWB)
    def ch_all_jobs = pre.jobs.flatMap { _meta, jobs -> [jobs].flatten() }.collect()

    // Spike sorting with the selected sorter (one task per job)
    SPIKESORT (
        params.sorter,
        ch_preprocessed
            .join( ch_binary, failOnMismatch: true, failOnDuplicate: true )
            .join( ch_motion, failOnMismatch: true, failOnDuplicate: true )
    )

    // Postprocessing (one task per job)
    EPHYS_POSTPROCESSING (
        ch_jobs
            .join( ch_preprocessed, failOnMismatch: true, failOnDuplicate: true )
            .join( ch_binary, failOnMismatch: true, failOnDuplicate: true )
            .join( ch_motion, failOnMismatch: true, failOnDuplicate: true )
            .join( SPIKESORT.out.spikesorted, failOnMismatch: true, failOnDuplicate: true ),
        ch_session
    )

    // Curation (one task per job)
    EPHYS_CURATION ( EPHYS_POSTPROCESSING.out.postprocessed )

    // Visualization (one task per job)
    EPHYS_VISUALIZATION (
        ch_jobs
            .join( ch_preprocessed, failOnMismatch: true, failOnDuplicate: true )
            .join( ch_viz, failOnMismatch: true, failOnDuplicate: true )
            .join( ch_motion, failOnMismatch: true, failOnDuplicate: true )
            .join( EPHYS_POSTPROCESSING.out.postprocessed, failOnMismatch: true, failOnDuplicate: true )
            .join( EPHYS_CURATION.out.unit_labels, failOnMismatch: true, failOnDuplicate: true )
            .join( SPIKESORT.out.data_process, failOnMismatch: true, failOnDuplicate: true ),
        ch_session
    )

    // Results collection: the files of every job (an empty list when a step produced none)
    def ch_data_process = ch_pre_process
        .mix( SPIKESORT.out.data_process, EPHYS_POSTPROCESSING.out.data_process,
              EPHYS_CURATION.out.data_process, EPHYS_VISUALIZATION.out.data_process )
    EPHYS_RESULTSCOLLECTOR (
        ch_session,
        ch_all_jobs,
        ch_preprocessed.map { _meta, files -> files }.flatten().collect().ifEmpty([]),
        ch_binary.map { _meta, files -> files }.flatten().collect().ifEmpty([]),
        ch_motion.map { _meta, files -> files }.flatten().collect().ifEmpty([]),
        SPIKESORT.out.spikesorted.map { _meta, files -> files }.flatten().collect().ifEmpty([]),
        SPIKESORT.out.motion.map { _meta, files -> files }.flatten().collect().ifEmpty([]),
        EPHYS_POSTPROCESSING.out.postprocessed.map { _meta, files -> files }.flatten().collect().ifEmpty([]),
        EPHYS_CURATION.out.curation.mix( EPHYS_CURATION.out.unit_labels )
            .map { _meta, files -> files }.flatten().collect().ifEmpty([]),
        EPHYS_VISUALIZATION.out.visualization.map { _meta, files -> files }.flatten().collect().ifEmpty([]),
        ch_data_process.map { _meta, files -> files }.flatten().collect().ifEmpty([])
    )
    def ch_collected = EPHYS_RESULTSCOLLECTOR.out.collected.collect()

    // Quality control (one task per job): starts as soon as this job's steps are done, from its own outputs
    EPHYS_QUALITYCONTROL (
        ch_jobs
            .join( ch_preprocessed, failOnMismatch: true, failOnDuplicate: true )
            .join( ch_motion, failOnMismatch: true, failOnDuplicate: true )
            .join( EPHYS_POSTPROCESSING.out.postprocessed, failOnMismatch: true, failOnDuplicate: true )
            .join( SPIKESORT.out.motion, failOnMismatch: true, failOnDuplicate: true )
            .join( EPHYS_CURATION.out.curation, failOnMismatch: true, failOnDuplicate: true )
            .join( EPHYS_CURATION.out.unit_labels, failOnMismatch: true, failOnDuplicate: true )
            .join( EPHYS_VISUALIZATION.out.visualization, failOnMismatch: true, failOnDuplicate: true )
            .join( ch_pre_process, failOnMismatch: true, failOnDuplicate: true ),
        ch_session
    )

    // Quality control collection
    EPHYS_QCCOLLECTOR (
        EPHYS_QUALITYCONTROL.out.json.collect(),
        EPHYS_QUALITYCONTROL.out.figures.collect()
    )

    // NWB: raw/LFP data, then the sorted units added to it
    NWB_ECEPHYS ( ch_session, ch_all_jobs )
    NWB_UNITS (
        ch_session,
        ch_all_jobs,
        ch_collected,
        NWB_ECEPHYS.out.nwb.flatten().collect()
    )

    emit:
    // published by main.nf into outputDir
    results = EPHYS_PROVENANCE.out.provenance
        .mix( EPHYS_RESULTSCOLLECTOR.out.collected, EPHYS_RESULTSCOLLECTOR.out.metadata,
              EPHYS_QCCOLLECTOR.out.json, EPHYS_QCCOLLECTOR.out.figures )
    nwb     = NWB_UNITS.out.nwb.mix( NWB_UNITS.out.error )
}

//
// One preprocessing task writes the files of every part (segment / shank) of its row, named <prefix><recording>...;
// this gives one item per part, [ meta [id: <recording>], files ] (an empty list when the part has none of them),
// with the recordings taken from the task's job_<recording>.json files
//
def byRecording(ch_jobs, ch_files, String prefix) {
    return ch_jobs
        .join( ch_files, failOnMismatch: true, failOnDuplicate: true )
        .flatMap { _meta, jobs, files ->
            def all_files = [files].flatten()
            [jobs].flatten().collect { job ->
                def recording = job.name.replaceFirst(~'^job_', '').replaceFirst(~'\\.json$', '')
                def stem = prefix + recording
                [ [ id: recording ], all_files.findAll { f -> f.name == stem || f.name.startsWith(stem + '.') || f.name.startsWith(stem + '_') } ]
            }
        }
}
