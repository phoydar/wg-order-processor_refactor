--
-- PostgreSQL database dump
--

\restrict bdxvILrvn8vaYpGBJCNfFdmhy6od7M6wIpIG2q48OXYvdkzxLdKImtvJIqLZDwS

-- Dumped from database version 16.11 (Debian 16.11-1.pgdg13+1)
-- Dumped by pg_dump version 16.13 (Homebrew)

SET statement_timeout = 0;
SET lock_timeout = 0;
SET idle_in_transaction_session_timeout = 0;
SET client_encoding = 'UTF8';
SET standard_conforming_strings = on;
SELECT pg_catalog.set_config('search_path', '', false);
SET check_function_bodies = false;
SET xmloption = content;
SET client_min_messages = warning;
SET row_security = off;

--
-- Name: public; Type: SCHEMA; Schema: -; Owner: -
--

CREATE SCHEMA public;


--
-- Name: activity_type_enum; Type: TYPE; Schema: public; Owner: -
--

CREATE TYPE public.activity_type_enum AS ENUM (
    'POSTBACK_FILE_CREATED',
    'POSTBACK_FILE_SENT',
    'POSTBACK_FILE_FAILED',
    'S3_UPLOAD_SUCCESS',
    'S3_UPLOAD_FAILED',
    'S3_DOWNLOAD_SUCCESS',
    'S3_DOWNLOAD_FAILED',
    'WEBHOOK_SENT',
    'WEBHOOK_RECEIVED',
    'WEBHOOK_FAILED',
    'EMAIL_SENT',
    'JOB_STARTED',
    'JOB_COMPLETED',
    'JOB_FAILED',
    'ACCEPTED_ORDER_POSTBACK_SUCCESS',
    'AZURE_BLOB_UPLOAD_SUCCESS',
    'AZURE_BLOB_UPLOAD_FAILED',
    'AZURE_BLOB_DOWNLOAD_SUCCESS',
    'AZURE_BLOB_DOWNLOAD_FAILED'
);


--
-- Name: invoice_items_insert_method_enum; Type: TYPE; Schema: public; Owner: -
--

CREATE TYPE public.invoice_items_insert_method_enum AS ENUM (
    'machine',
    'hand'
);


--
-- Name: invoice_items_product_item_type_enum; Type: TYPE; Schema: public; Owner: -
--

CREATE TYPE public.invoice_items_product_item_type_enum AS ENUM (
    'synthetic',
    'paper',
    'postercheck',
    'envelope',
    'palletization'
);


--
-- Name: jobs_erp_system_enum; Type: TYPE; Schema: public; Owner: -
--

CREATE TYPE public.jobs_erp_system_enum AS ENUM (
    'PACE',
    'SITEFLOW'
);


--
-- Name: order_assets_status_enum; Type: TYPE; Schema: public; Owner: -
--

CREATE TYPE public.order_assets_status_enum AS ENUM (
    'PENDING',
    'UPLOADING',
    'UPLOADED',
    'VERIFIED',
    'FAILED'
);


--
-- Name: postback_files_status_enum; Type: TYPE; Schema: public; Owner: -
--

CREATE TYPE public.postback_files_status_enum AS ENUM (
    'PENDING',
    'GENERATED',
    'SENT',
    'FAILED'
);


--
-- Name: returns_report_status_enum; Type: TYPE; Schema: public; Owner: -
--

CREATE TYPE public.returns_report_status_enum AS ENUM (
    'pending',
    'reported',
    'failed'
);


--
-- Name: sales_orders_insert_method_enum; Type: TYPE; Schema: public; Owner: -
--

CREATE TYPE public.sales_orders_insert_method_enum AS ENUM (
    'machine',
    'hand'
);


--
-- Name: shipments_source_enum; Type: TYPE; Schema: public; Owner: -
--

CREATE TYPE public.shipments_source_enum AS ENUM (
    'SITEFLOW',
    'WORLDSHIP',
    'SHIPMANAGER',
    'PROCESS_SHIPPER',
    'SHIPPING_API',
    'MANUAL'
);


--
-- Name: shipping_audit_logs_audit_type_enum; Type: TYPE; Schema: public; Owner: -
--

CREATE TYPE public.shipping_audit_logs_audit_type_enum AS ENUM (
    'SHIPPING_METHOD_CHANGED',
    'ADDRESS_VALIDATED',
    'ADDRESS_CORRECTED',
    'ADDRESS_MANUALLY_UPDATED',
    'SHIPMENT_CREATED',
    'SHIPMENT_CANCELLED',
    'SHIPMENT_VOIDED',
    'SHIPMENT_REPRINTED',
    'SHIPPING_COST_ADJUSTED',
    'THIRD_PARTY_BILLING_ADDED',
    'SHIPMENT_STATUS_CHANGED'
);


--
-- Name: siteflow_batches_status_enum; Type: TYPE; Schema: public; Owner: -
--

CREATE TYPE public.siteflow_batches_status_enum AS ENUM (
    'live',
    'completed'
);


--
-- Name: update_orders_insert_method_enum; Type: TYPE; Schema: public; Owner: -
--

CREATE TYPE public.update_orders_insert_method_enum AS ENUM (
    'hand',
    'machine'
);


--
-- Name: refresh_jobs_with_order_counts(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.refresh_jobs_with_order_counts() RETURNS void
    LANGUAGE plpgsql
    AS $$
      BEGIN
        REFRESH MATERIALIZED VIEW CONCURRENTLY "jobs_with_order_counts";
      END;
      $$;


--
-- Name: vw_invoice_order_details_update(text[]); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.vw_invoice_order_details_update(job_nums text[]) RETURNS TABLE("Job Number" text, "Sales Order Number" text, "Order Type" text, "Date Order Placed" date, "Date Order Closed" date, "Carrier" text, "Product Sku" text, "Prodcut Name" text, "Poster Size" text, "Product Item Type" text, "Qty Ordered" integer, "Qty Shipped" integer, "Price Unit" numeric, "Price Extended" numeric, "Insert Method" text, "Version" text)
    LANGUAGE plpgsql STABLE
    AS $$
BEGIN
    RETURN QUERY

    SELECT
        ii.job_number,
        ii.sales_order_number,
        ii.order_type,
        ii.date_order_placed,
        ii.date_order_closed,
        ii.carrier,
        ii.product_sku,
        ii.product_name,
        ii.poster_size,
        ii.product_item_type,
        ii.qty_ordered,
        ii.qty_shipped,
        CASE
            WHEN ii.product_item_type = 'envelope' AND so.insert_method = 'machine' THEN 0.85
            ELSE ii.price_unit
        END,
        CASE
            WHEN ii.product_item_type = 'envelope' AND so.insert_method = 'machine' THEN ii.qty_ordered * 0.85
            ELSE ii.price_extended
        END,
        so.insert_method,
        so.version
    FROM invoice_items ii
    JOIN sales_orders so ON ii.sales_order_number = so.sales_order_number
    WHERE ii.job_number = ANY(job_nums)

    UNION ALL

    SELECT
        uo.job_number,
        uo.sales_order_number,
        'Update',
        uo.date_order_placed,
        uo.date_order_closed,
        'USPS',
        'GOVD-PALLETIZATION',
        'GovDocs Palletization Fee',
        'N/A',
        'palletization',
        1,
        1,
        0.05,
        0.05,
        uo.insert_method,
        uo.version
    FROM (
        SELECT DISTINCT ON (ii.sales_order_number)
            ii.job_number,
            ii.sales_order_number,
            ii.date_order_placed,
            ii.date_order_closed,
            so.insert_method,
            so.version
        FROM invoice_items ii
        JOIN sales_orders so ON ii.sales_order_number = so.sales_order_number
        WHERE ii.carrier ILIKE '%usps%'
          AND ii.order_type = 'Update'
          AND ii.job_number = ANY(job_nums)
    ) uo

    ORDER BY "Sales Order Number", "Product Sku";

END;
$$;


SET default_tablespace = '';

SET default_table_access_method = heap;

--
-- Name: activity_logs; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.activity_logs (
    id uuid DEFAULT public.uuid_generate_v4() NOT NULL,
    activity_type public.activity_type_enum NOT NULL,
    entity_type character varying,
    entity_id character varying,
    user_id character varying,
    description text,
    metadata jsonb,
    status character varying,
    is_error boolean DEFAULT false NOT NULL,
    error_message text,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL
);


--
-- Name: api_integration_logs; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.api_integration_logs (
    id uuid DEFAULT public.uuid_generate_v4() NOT NULL,
    request_type character varying(50) NOT NULL,
    api_integration_name character varying(50) NOT NULL,
    log_type character varying(30) NOT NULL,
    request_url text,
    request_body text,
    response_status character varying(10),
    response_body text,
    error_found boolean DEFAULT false NOT NULL,
    error_message text,
    created_date_time timestamp without time zone DEFAULT now() NOT NULL
);


--
-- Name: COLUMN api_integration_logs.log_type; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON COLUMN public.api_integration_logs.log_type IS 'Type of log (e.g. APIOut, APIIn)';


--
-- Name: app_configurations; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.app_configurations (
    id uuid DEFAULT public.uuid_generate_v4() NOT NULL,
    config_key character varying(100) NOT NULL,
    config_value text NOT NULL,
    config_type character varying(50) DEFAULT 'string'::character varying NOT NULL,
    description text,
    is_sensitive boolean DEFAULT false NOT NULL,
    updated_by character varying(100),
    created_at timestamp without time zone DEFAULT now() NOT NULL,
    updated_at timestamp without time zone DEFAULT now() NOT NULL
);


--
-- Name: customers; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.customers (
    id uuid DEFAULT public.uuid_generate_v4() NOT NULL,
    customer_code character varying NOT NULL,
    name character varying NOT NULL,
    status boolean NOT NULL,
    external_id character varying,
    email character varying,
    phone character varying,
    created_date timestamp without time zone DEFAULT now() NOT NULL,
    updated_date timestamp without time zone DEFAULT now() NOT NULL
);


--
-- Name: jobs; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.jobs (
    job_number character varying NOT NULL,
    source_file_name character varying NOT NULL,
    customer_code character varying NOT NULL,
    erp_system public.jobs_erp_system_enum NOT NULL,
    status character varying DEFAULT 'pending'::character varying NOT NULL,
    submission_count integer DEFAULT 1 NOT NULL,
    "isReadyForProduction" boolean DEFAULT false NOT NULL,
    created_date timestamp without time zone DEFAULT now() NOT NULL,
    updated_date timestamp without time zone DEFAULT now() NOT NULL,
    errors text,
    total_buckets integer,
    processed_buckets integer DEFAULT 0,
    currently_processing_bucket character varying,
    is_test boolean DEFAULT false NOT NULL,
    submission_date timestamp without time zone,
    completed_date timestamp without time zone,
    event_fee numeric(10,2)
);


--
-- Name: shipments; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.shipments (
    id uuid DEFAULT public.uuid_generate_v4() NOT NULL,
    shipment_id character varying,
    job_number character varying NOT NULL,
    sales_order_number character varying NOT NULL,
    tracking_number character varying NOT NULL,
    carrier_service character varying NOT NULL,
    carrier_alias character varying NOT NULL,
    published_cost numeric(10,2) DEFAULT '0'::numeric NOT NULL,
    negotiated_cost numeric(10,2) DEFAULT 0,
    incentives numeric(10,2) DEFAULT '0'::numeric NOT NULL,
    ship_date timestamp with time zone NOT NULL,
    source public.shipments_source_enum NOT NULL,
    address_to jsonb NOT NULL,
    wall_data jsonb,
    source_data jsonb NOT NULL,
    created_date timestamp without time zone DEFAULT now() NOT NULL,
    updated_date timestamp without time zone DEFAULT now() NOT NULL,
    shipping_charges character varying,
    carrier_code character varying
);


--
-- Name: COLUMN shipments.published_cost; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON COLUMN public.shipments.published_cost IS 'Published cost of the shipment';


--
-- Name: COLUMN shipments.negotiated_cost; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON COLUMN public.shipments.negotiated_cost IS 'Negotiated cost of the shipment';


--
-- Name: COLUMN shipments.incentives; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON COLUMN public.shipments.incentives IS 'Combined value of all discounts and rebates';


--
-- Name: daily_shipment_metrics; Type: VIEW; Schema: public; Owner: -
--

CREATE VIEW public.daily_shipment_metrics AS
 SELECT date(s.created_date) AS ship_date,
    s.job_number,
    j.customer_code,
    c.name AS customer_name,
    j.status AS job_status,
    s.carrier_alias,
    count(*) AS shipment_count
   FROM ((public.shipments s
     JOIN public.jobs j ON (((s.job_number)::text = (j.job_number)::text)))
     LEFT JOIN public.customers c ON (((j.customer_code)::text = (c.customer_code)::text)))
  GROUP BY (date(s.created_date)), s.job_number, j.customer_code, c.name, j.status, s.carrier_alias;


--
-- Name: gov_docs_pricing; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.gov_docs_pricing (
    id integer NOT NULL,
    size character varying,
    media character varying,
    price numeric(10,2) NOT NULL,
    item_type text NOT NULL,
    description character varying NOT NULL,
    created_date timestamp with time zone NOT NULL,
    updated_date timestamp with time zone NOT NULL,
    unit_thickness numeric(10,4),
    unit_weight numeric(10,4),
    color_requirement character varying(50),
    status character varying(20) DEFAULT 'active'::character varying
);


--
-- Name: gov_docs_pricing_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.gov_docs_pricing_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: gov_docs_pricing_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.gov_docs_pricing_id_seq OWNED BY public.gov_docs_pricing.id;


--
-- Name: gov_docs_skus; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.gov_docs_skus (
    id integer NOT NULL,
    sku character varying NOT NULL,
    product_name character varying NOT NULL,
    material character varying,
    format character varying,
    page_count integer,
    sheet_count integer,
    color_requirement character varying,
    size character varying,
    weight numeric(10,3),
    unit_weight numeric(10,3),
    unit_price numeric(10,2),
    status character varying,
    is_duplex boolean,
    created_at timestamp without time zone DEFAULT now() NOT NULL,
    updated_at timestamp without time zone DEFAULT now() NOT NULL,
    unit_thickness numeric(10,3),
    total_thickness numeric(10,3)
);


--
-- Name: gov_docs_skus_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.gov_docs_skus_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: gov_docs_skus_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.gov_docs_skus_id_seq OWNED BY public.gov_docs_skus.id;


--
-- Name: invoice_items; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.invoice_items (
    id uuid DEFAULT public.uuid_generate_v4() NOT NULL,
    job_number character varying NOT NULL,
    sales_order_number character varying NOT NULL,
    order_type character varying NOT NULL,
    date_order_placed timestamp without time zone NOT NULL,
    date_order_closed timestamp without time zone NOT NULL,
    date_last_shipment timestamp without time zone NOT NULL,
    carrier character varying NOT NULL,
    third_party_account_number character varying,
    product_sku character varying NOT NULL,
    product_name character varying NOT NULL,
    poster_size character varying NOT NULL,
    product_item_type public.invoice_items_product_item_type_enum NOT NULL,
    qty_ordered integer NOT NULL,
    qty_shipped integer NOT NULL,
    sheets integer NOT NULL,
    price_unit numeric(10,2) NOT NULL,
    price_extended numeric(10,2) NOT NULL,
    is_duplex boolean NOT NULL,
    shipment_actual_cost numeric(10,2) NOT NULL,
    net_shipping_cost numeric(10,2) NOT NULL,
    shipping_adjustments numeric(10,2) NOT NULL,
    created_at timestamp without time zone DEFAULT now() NOT NULL,
    updated_at timestamp without time zone DEFAULT now() NOT NULL,
    postback_file_name character varying,
    insert_method public.invoice_items_insert_method_enum,
    version character varying
);


--
-- Name: job_items; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.job_items (
    id uuid DEFAULT public.uuid_generate_v4() NOT NULL,
    job_number character varying NOT NULL,
    part character varying NOT NULL,
    size character varying NOT NULL,
    media character varying NOT NULL,
    quantity integer NOT NULL,
    large_quantity integer DEFAULT 0 NOT NULL,
    daily_quantity integer DEFAULT 0 NOT NULL,
    update_quantity integer DEFAULT 0 NOT NULL,
    sheet_count integer NOT NULL,
    pages integer NOT NULL,
    is_duplex boolean DEFAULT false NOT NULL,
    press character varying,
    pace_item_template character varying,
    created_date timestamp without time zone DEFAULT now() NOT NULL,
    updated_date timestamp without time zone DEFAULT now() NOT NULL,
    sku character varying
);


--
-- Name: job_parts; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.job_parts (
    id uuid DEFAULT public.uuid_generate_v4() NOT NULL,
    job_number character varying NOT NULL,
    item_template character varying NOT NULL,
    description character varying NOT NULL,
    qty_ordered integer NOT NULL,
    num_sigs integer,
    press character varying NOT NULL,
    format character varying NOT NULL,
    finished_size character varying NOT NULL,
    production_status character varying NOT NULL,
    is_processed boolean DEFAULT false NOT NULL,
    created_date timestamp without time zone DEFAULT now() NOT NULL,
    updated_date timestamp without time zone DEFAULT now() NOT NULL,
    product_sku character varying,
    part_number character varying
);


--
-- Name: job_sequences; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.job_sequences (
    id integer NOT NULL,
    current_sequence integer NOT NULL,
    updated_at timestamp without time zone NOT NULL
);


--
-- Name: job_sequences_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.job_sequences_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: job_sequences_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.job_sequences_id_seq OWNED BY public.job_sequences.id;


--
-- Name: job_shipping_summaries; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.job_shipping_summaries (
    id uuid DEFAULT public.uuid_generate_v4() NOT NULL,
    job_number character varying NOT NULL,
    shipping_method character varying NOT NULL,
    quantity integer NOT NULL,
    daily_quantity integer DEFAULT 0 NOT NULL,
    large_quantity integer DEFAULT 0 NOT NULL,
    update_quantity integer DEFAULT 0,
    created_date timestamp without time zone DEFAULT now() NOT NULL,
    updated_date timestamp without time zone DEFAULT now() NOT NULL
);


--
-- Name: sales_orders; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.sales_orders (
    id uuid DEFAULT public.uuid_generate_v4() NOT NULL,
    job_number character varying NOT NULL,
    sales_order_number character varying NOT NULL,
    source_order_id character varying,
    status character varying NOT NULL,
    created_date timestamp without time zone DEFAULT now() NOT NULL,
    updated_date timestamp without time zone DEFAULT now() NOT NULL,
    customer_code character varying NOT NULL,
    ship_via character varying NOT NULL,
    shipping_addressee character varying NOT NULL,
    shipping_attention character varying,
    shipping_address_1 character varying NOT NULL,
    shipping_address_2 character varying,
    shipping_city character varying NOT NULL,
    shipping_state_province character varying NOT NULL,
    shipping_zip character varying NOT NULL,
    shipping_country character varying NOT NULL,
    shipping_phone character varying,
    transaction_name character varying,
    third_party_account_number character varying,
    shipping_cost numeric(10,2),
    net_shipping_cost numeric(10,2),
    shipping_adjustments numeric(10,2),
    shipping_adjustment_details jsonb,
    "packageLabelId" character varying NOT NULL,
    poster_check_enabled character varying,
    tracking_number character varying,
    poster_check_code character varying,
    custom_form character varying,
    order_header_id uuid NOT NULL,
    wall_number integer,
    is_test boolean DEFAULT false NOT NULL,
    weight numeric(10,2),
    dimensional_weight numeric(10,2),
    billable_weight numeric(10,2),
    ship_date timestamp without time zone,
    transaction_id character varying,
    insert_method character varying,
    version character varying,
    invoiced boolean DEFAULT false,
    cancelled_at timestamp without time zone,
    cancelled_by character varying,
    cancellation_reason text
);


--
-- Name: jobs_with_order_counts; Type: MATERIALIZED VIEW; Schema: public; Owner: -
--

CREATE MATERIALIZED VIEW public.jobs_with_order_counts AS
 SELECT j.job_number,
    j.customer_code,
    j.status,
    j.source_file_name,
    j.created_date,
    j.completed_date,
    c.name AS customer_name,
    COALESCE(count(so.sales_order_number), (0)::bigint) AS sales_order_count
   FROM ((public.jobs j
     LEFT JOIN public.customers c ON (((j.customer_code)::text = (c.customer_code)::text)))
     LEFT JOIN public.sales_orders so ON (((j.job_number)::text = (so.job_number)::text)))
  GROUP BY j.job_number, j.customer_code, j.status, j.source_file_name, j.created_date, j.completed_date, c.name
  WITH NO DATA;


--
-- Name: migrations; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.migrations (
    id integer NOT NULL,
    "timestamp" bigint NOT NULL,
    name character varying NOT NULL
);


--
-- Name: migrations_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.migrations_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: migrations_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.migrations_id_seq OWNED BY public.migrations.id;


--
-- Name: order_assets; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.order_assets (
    id uuid DEFAULT public.uuid_generate_v4() NOT NULL,
    "orderId" character varying NOT NULL,
    sku character varying NOT NULL,
    status public.order_assets_status_enum DEFAULT 'PENDING'::public.order_assets_status_enum NOT NULL,
    "s3Key" character varying,
    processing_attempt_id character varying,
    error_message character varying,
    asset_url character varying,
    created_at timestamp without time zone DEFAULT now() NOT NULL,
    updated_at timestamp without time zone DEFAULT now() NOT NULL,
    uploaded_at timestamp without time zone,
    verified_at timestamp without time zone
);


--
-- Name: order_headers; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.order_headers (
    id uuid DEFAULT public.uuid_generate_v4() NOT NULL,
    file_name character varying NOT NULL,
    customer_code character varying DEFAULT 'GOVDOCS'::character varying NOT NULL,
    job_number character varying,
    raw_data jsonb NOT NULL,
    uploaded_at timestamp without time zone DEFAULT now() NOT NULL,
    processed_at timestamp without time zone,
    is_processed boolean DEFAULT false NOT NULL,
    job_id character varying
);


--
-- Name: order_lines; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.order_lines (
    id uuid DEFAULT public.uuid_generate_v4() NOT NULL,
    description character varying NOT NULL,
    component_sku character varying NOT NULL,
    "lineNumber" character varying NOT NULL,
    quantity integer NOT NULL,
    weight numeric(10,2) NOT NULL,
    type character varying NOT NULL,
    "finishedSize" character varying,
    material character varying,
    sales_order_number character varying NOT NULL,
    sku_data json,
    meta_data jsonb,
    is_test boolean DEFAULT false NOT NULL,
    created_at timestamp without time zone DEFAULT now() NOT NULL,
    updated_at timestamp without time zone DEFAULT now() NOT NULL
);


--
-- Name: order_versions; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.order_versions (
    id uuid DEFAULT public.uuid_generate_v4() NOT NULL,
    version_identifier character varying NOT NULL,
    version_number integer NOT NULL,
    total_orders_in_version integer NOT NULL,
    total_items_in_version integer NOT NULL,
    unique_sales_order_count integer NOT NULL,
    job_number character varying NOT NULL,
    is_test boolean DEFAULT false NOT NULL,
    created_date timestamp without time zone DEFAULT now() NOT NULL,
    updated_date timestamp without time zone DEFAULT now() NOT NULL,
    sales_order_number character varying NOT NULL
);


--
-- Name: pace_item_templates; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.pace_item_templates (
    code character varying NOT NULL,
    identifier character varying,
    description character varying NOT NULL,
    customer character varying NOT NULL,
    sales_category integer NOT NULL,
    min_qty numeric(10,0),
    max_qty numeric(10,0),
    press character varying,
    media character varying,
    size character varying,
    format character varying,
    status character varying,
    created_date timestamp without time zone DEFAULT now() NOT NULL,
    updated_date timestamp without time zone DEFAULT now() NOT NULL
);


--
-- Name: permissions; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.permissions (
    id uuid DEFAULT public.uuid_generate_v4() NOT NULL,
    name character varying,
    description character varying,
    "isActive" boolean DEFAULT true NOT NULL,
    "createdAt" timestamp without time zone DEFAULT now() NOT NULL,
    "updatedAt" timestamp without time zone DEFAULT now() NOT NULL
);


--
-- Name: postback_files; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.postback_files (
    id uuid DEFAULT public.uuid_generate_v4() NOT NULL,
    customer_id character varying DEFAULT 'GOVDOCS'::character varying NOT NULL,
    file_path character varying NOT NULL,
    created_at timestamp without time zone DEFAULT now() NOT NULL,
    status public.postback_files_status_enum DEFAULT 'PENDING'::public.postback_files_status_enum NOT NULL,
    row_count integer DEFAULT 0 NOT NULL,
    sales_order_count integer DEFAULT 0 NOT NULL
);


--
-- Name: return_reasons; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.return_reasons (
    id uuid DEFAULT public.uuid_generate_v4() NOT NULL,
    reason_text character varying NOT NULL,
    category character varying,
    is_active boolean DEFAULT true NOT NULL,
    is_predefined boolean DEFAULT false NOT NULL,
    usage_count integer DEFAULT 0 NOT NULL,
    created_by character varying,
    created_date timestamp without time zone DEFAULT now() NOT NULL,
    last_used_date timestamp without time zone
);


--
-- Name: returns; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.returns (
    id uuid DEFAULT public.uuid_generate_v4() NOT NULL,
    sales_order_number character varying NOT NULL,
    return_reason character varying NOT NULL,
    return_date timestamp without time zone NOT NULL,
    processed_by character varying NOT NULL,
    invoice_number character varying,
    carrier character varying,
    created_date timestamp without time zone DEFAULT now() NOT NULL,
    updated_date timestamp without time zone DEFAULT now() NOT NULL,
    report_status public.returns_report_status_enum DEFAULT 'pending'::public.returns_report_status_enum NOT NULL,
    report_date timestamp without time zone
);


--
-- Name: role_permissions; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.role_permissions (
    id uuid DEFAULT public.uuid_generate_v4() NOT NULL,
    role character varying NOT NULL,
    permission character varying NOT NULL,
    "createdAt" timestamp without time zone DEFAULT now() NOT NULL
);


--
-- Name: sales_order_errors; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.sales_order_errors (
    id uuid DEFAULT public.uuid_generate_v4() NOT NULL,
    sales_order_id uuid,
    error_type character varying NOT NULL,
    department character varying NOT NULL,
    description text NOT NULL,
    severity character varying DEFAULT 'medium'::character varying NOT NULL,
    root_cause text,
    corrective_action text,
    reported_by character varying NOT NULL,
    reported_by_id uuid NOT NULL,
    responsible_party character varying,
    occurred_at timestamp without time zone DEFAULT now() NOT NULL,
    resolved boolean DEFAULT false NOT NULL,
    resolved_at timestamp without time zone,
    resolved_by character varying,
    created_at timestamp without time zone DEFAULT now() NOT NULL,
    updated_at timestamp without time zone DEFAULT now() NOT NULL,
    affected_order_count integer DEFAULT 1 NOT NULL,
    batch_identifier character varying
);


--
-- Name: shipping_audit_logs; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.shipping_audit_logs (
    id uuid DEFAULT public.uuid_generate_v4() NOT NULL,
    sales_order_number character varying NOT NULL,
    job_number character varying,
    shipment_id character varying,
    tracking_number character varying,
    audit_type public.shipping_audit_logs_audit_type_enum NOT NULL,
    field_name character varying NOT NULL,
    old_value text,
    new_value text,
    change_reason character varying,
    metadata jsonb,
    changed_by character varying,
    changed_at timestamp without time zone DEFAULT now() NOT NULL,
    source_system character varying
);


--
-- Name: siteflow_batches; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.siteflow_batches (
    id uuid DEFAULT public.uuid_generate_v4() NOT NULL,
    batch_id character varying NOT NULL,
    job_number character varying,
    "isClosed" boolean DEFAULT false NOT NULL,
    created_date timestamp without time zone DEFAULT now() NOT NULL,
    updated_date timestamp without time zone DEFAULT now() NOT NULL,
    batch_number integer NOT NULL,
    bucket_id character varying,
    "isReprint" boolean DEFAULT false NOT NULL,
    batch_data jsonb NOT NULL,
    "paceProcessed" boolean DEFAULT false NOT NULL,
    "pacePartNumber" integer,
    "jobPartNumber" integer,
    status public.siteflow_batches_status_enum,
    main_batch_id character varying
);


--
-- Name: siteflow_buckets; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.siteflow_buckets (
    _id character varying NOT NULL,
    hash character varying NOT NULL,
    "accountId" character varying NOT NULL,
    "batchRuleId" character varying NOT NULL,
    "productId" character varying NOT NULL,
    name character varying NOT NULL,
    "batchBy" json NOT NULL,
    "closeDate" timestamp without time zone,
    exact boolean,
    "multiProductBatching" boolean,
    threshold integer,
    "maxThreshold" integer,
    quantity integer,
    "itemCount" integer NOT NULL,
    "jobCount" integer NOT NULL,
    closed timestamp without time zone,
    batch_ids text,
    "itemsUpdatedAt" timestamp without time zone NOT NULL,
    aggregations json NOT NULL,
    "createdAt" timestamp without time zone NOT NULL,
    "updatedAt" timestamp without time zone NOT NULL,
    __v integer NOT NULL,
    job_number character varying
);


--
-- Name: siteflow_orders; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.siteflow_orders (
    id uuid DEFAULT public.uuid_generate_v4() NOT NULL,
    sales_order_number character varying NOT NULL,
    source_order_id character varying,
    order_data jsonb NOT NULL,
    submission_response jsonb,
    status character varying DEFAULT 'PENDING'::character varying NOT NULL,
    created_date timestamp without time zone DEFAULT now() NOT NULL,
    updated_date timestamp without time zone DEFAULT now() NOT NULL,
    error_message character varying,
    siteflow_order_id character varying,
    job_number character varying,
    batch_id uuid,
    main_batch_number character varying,
    version character varying DEFAULT '01'::character varying,
    is_test boolean DEFAULT false NOT NULL,
    full_order_data jsonb
);


--
-- Name: siteflow_webhook_events; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.siteflow_webhook_events (
    id uuid DEFAULT public.uuid_generate_v4() NOT NULL,
    event_type character varying NOT NULL,
    raw_data jsonb NOT NULL,
    created_at timestamp without time zone DEFAULT now() NOT NULL
);


--
-- Name: update_orders; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.update_orders (
    id uuid DEFAULT public.uuid_generate_v4() NOT NULL,
    sales_order_number character varying NOT NULL,
    job_number character varying,
    status character varying DEFAULT 'pending'::character varying NOT NULL,
    created_date timestamp without time zone DEFAULT now() NOT NULL,
    updated_date timestamp without time zone DEFAULT now() NOT NULL,
    ship_via character varying NOT NULL,
    shipping_addressee character varying NOT NULL,
    shipping_attention character varying,
    shipping_address_1 character varying NOT NULL,
    shipping_address_2 character varying,
    shipping_city character varying NOT NULL,
    shipping_state_province character varying NOT NULL,
    shipping_zip character varying NOT NULL,
    shipping_country character varying NOT NULL,
    shipping_phone character varying,
    transaction_name character varying,
    third_party_account_number character varying,
    package_label_id character varying NOT NULL,
    poster_check_enabled character varying,
    tracking_number character varying,
    poster_check_code character varying,
    custom_form character varying DEFAULT 'Update'::character varying NOT NULL,
    is_test boolean DEFAULT false NOT NULL,
    weight numeric(10,2),
    transaction_id character varying,
    insert_method character varying,
    version character varying,
    cass_verified boolean,
    is_selected boolean DEFAULT false NOT NULL,
    selected_by character varying,
    selected_at timestamp without time zone,
    carrier_label_error boolean DEFAULT false NOT NULL
);


--
-- Name: ups_invoices; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.ups_invoices (
    id uuid DEFAULT public.uuid_generate_v4() NOT NULL,
    account_number character varying NOT NULL,
    invoice_number character varying NOT NULL,
    invoice_date date NOT NULL,
    tracking_number character varying,
    adjustment character varying,
    pickup_number character varying,
    pickup_record_number character varying,
    original_address text,
    corrected_address text,
    reference_number_1 character varying,
    reference_number_2 character varying,
    reference_number_3 character varying,
    reference_number_4 character varying,
    reference_number_5 character varying,
    zone character varying,
    service_type character varying,
    shipping_system character varying,
    published_charge numeric(10,2),
    incentives numeric(10,2),
    net_amount_due numeric(10,2),
    customer_id uuid,
    created_date timestamp without time zone DEFAULT now() NOT NULL,
    updated_date timestamp without time zone DEFAULT now() NOT NULL,
    acknowledged boolean DEFAULT false
);


--
-- Name: users; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.users (
    id uuid DEFAULT public.uuid_generate_v4() NOT NULL,
    username character varying NOT NULL,
    password character varying NOT NULL,
    "firstName" character varying,
    "lastName" character varying,
    email character varying,
    "isActive" boolean DEFAULT true NOT NULL,
    "createdAt" timestamp without time zone DEFAULT now() NOT NULL,
    "updatedAt" timestamp without time zone DEFAULT now() NOT NULL,
    roles text DEFAULT 'customer'::text NOT NULL,
    customer_id uuid
);


--
-- Name: vw_freight_details_tab_view_v2; Type: VIEW; Schema: public; Owner: -
--

CREATE VIEW public.vw_freight_details_tab_view_v2 AS
 SELECT DISTINCT ON (ii.sales_order_number) so.job_number AS "Job Number",
    so.sales_order_number AS "Sales Order Number",
    so.custom_form AS "Order Type",
    to_char(ii.date_order_placed, 'YYYY-MM-DD'::text) AS "Date Order Placed",
    to_char(ii.date_order_closed, 'YYYY-MM-DD'::text) AS "Date Order Closed",
        CASE
            WHEN (((so.custom_form)::text = 'Update'::text) AND ((so.job_number)::text !~~ 'GOVDOCU%'::text) AND ((ii.carrier)::text = 'USPS MM'::text)) THEN 'USPS First Class Flat'::character varying
            ELSE ii.carrier
        END AS "Carrier",
    round(
        CASE
            WHEN ((ii.carrier)::text = 'USPS Ground Advantage'::text) THEN (ii.net_shipping_cost * 1.10)
            WHEN ((((ii.shipment_actual_cost / NULLIF(ii.net_shipping_cost, (0)::numeric)) - (1)::numeric) * (100)::numeric) > (35)::numeric) THEN (ii.net_shipping_cost * 1.35)
            ELSE ii.shipment_actual_cost
        END, 2) AS "Shipping Actual Cost",
    ii.shipment_actual_cost AS "Original Shipping Actual Cost",
    (round(COALESCE(so.net_shipping_cost, (0)::numeric), 2))::numeric(12,2) AS "Original Net Shipping Cost",
    round(
        CASE
            WHEN ((ii.carrier)::text = 'USPS Ground Advantage'::text) THEN 0.10
            WHEN (ii.net_shipping_cost = (0)::numeric) THEN (0)::numeric
            ELSE ((ii.shipment_actual_cost / ii.net_shipping_cost) - (1)::numeric)
        END, 2) AS "Markup %",
    so.third_party_account_number AS "Third Party Account #",
    so.tracking_number AS "Tracking Number"
   FROM (public.invoice_items ii
     LEFT JOIN public.sales_orders so ON (((so.sales_order_number)::text = (ii.sales_order_number)::text)));


--
-- Name: vw_full_order_details_w_shipment; Type: VIEW; Schema: public; Owner: -
--

CREATE VIEW public.vw_full_order_details_w_shipment AS
 SELECT so.job_number AS "Job Number",
    (line_data.value ->> 'Sales Order #'::text) AS "Sales Order #",
    (line_data.value ->> 'Item'::text) AS "Item",
    (line_data.value ->> 'SKU'::text) AS "SKU",
    (line_data.value ->> 'Size'::text) AS "Size",
    (line_data.value ->> 'Media'::text) AS "Media",
    (line_data.value ->> 'Quantity'::text) AS "Quantity",
    (line_data.value ->> 'Ship Via'::text) AS "Ship Via",
    (line_data.value ->> 'Shipping Addressee'::text) AS "Shipping Addressee",
    (line_data.value ->> 'Shipping Attention'::text) AS "Shipping Attention",
    (line_data.value ->> 'Shipping Address 1'::text) AS "Shipping Address 1",
    (line_data.value ->> 'Shipping Address 2'::text) AS "Shipping Address 2",
    (line_data.value ->> 'Shipping City'::text) AS "Shipping City",
    (line_data.value ->> 'Shipping State/Province'::text) AS "Shipping State/Province",
    (line_data.value ->> 'Shipping Zip'::text) AS "Shipping Zip",
    (line_data.value ->> 'Shipping Country'::text) AS "Shipping Country",
    (line_data.value ->> 'Shipping Phone'::text) AS "Shipping Phone",
    (line_data.value ->> 'Transaction : Name (Internal Only)'::text) AS "Transaction : Name (Internal Only)",
    (line_data.value ->> '3rd Party Account #'::text) AS "3rd Party Account #",
    (line_data.value ->> 'Package Label ID'::text) AS "Package Label ID",
    (line_data.value ->> 'Poster Check Enabeled'::text) AS "Poster Check Enabeled",
    COALESCE(so.tracking_number, ((line_data.value ->> 'Tracking Number'::text))::character varying) AS "Tracking Number",
    COALESCE(so.poster_check_code, ((line_data.value ->> 'Poster Check Code'::text))::character varying) AS "Poster Check Code",
    (line_data.value ->> 'Transaction ID'::text) AS "Transaction ID",
    (line_data.value ->> 'Weight'::text) AS "Weight",
    (line_data.value ->> 'Custom Item Type (Internal Only)'::text) AS "Custom Item Type (Internal Only)",
    (line_data.value ->> 'Custom Service Type (Internal Only)'::text) AS "Custom Service Type (Internal Only)",
    (line_data.value ->> 'Custom Form'::text) AS "Custom Form",
    sh.published_cost,
    sh.negotiated_cost,
    sh.carrier_alias,
    sh.carrier_service,
    sh.carrier_code
   FROM (((public.sales_orders so
     JOIN public.order_headers oh ON ((so.order_header_id = oh.id)))
     LEFT JOIN public.shipments sh ON (((sh.sales_order_number)::text = (so.sales_order_number)::text)))
     CROSS JOIN LATERAL jsonb_array_elements(oh.raw_data) line_data(value))
  WHERE ((line_data.value ->> 'Sales Order #'::text) = (so.sales_order_number)::text)
  ORDER BY so.sales_order_number;


--
-- Name: vw_invoice_freight_details_tab; Type: VIEW; Schema: public; Owner: -
--

CREATE VIEW public.vw_invoice_freight_details_tab AS
 SELECT DISTINCT ON (ii.sales_order_number) so.job_number AS "Job Number",
    (so.sales_order_number)::text AS "Sales Order Number",
    so.custom_form AS "Order Type",
    to_char(ii.date_order_placed, 'YYYY-MM-DD'::text) AS "Date Order Placed",
    to_char(ii.date_order_closed, 'YYYY-MM-DD'::text) AS "Date Order Closed",
    ii.carrier AS "Carrier",
        CASE
            WHEN (((ii.carrier)::text = 'USPS MM'::text) AND ((so.custom_form)::text <> 'Update'::text)) THEN 'USPS First Class Flat'::text
            ELSE NULL::text
        END AS "Carrier Final",
    round(
        CASE
            WHEN ((ii.carrier)::text = 'USPS Ground Advantage'::text) THEN (ii.net_shipping_cost * 1.10)
            WHEN ((((ii.shipment_actual_cost / NULLIF(ii.net_shipping_cost, (0)::numeric)) - (1)::numeric) * (100)::numeric) > (35)::numeric) THEN (ii.net_shipping_cost * 1.35)
            ELSE ii.shipment_actual_cost
        END, 2) AS "Shipping Actual Cost",
    ii.shipment_actual_cost AS "Original Shipping Actual Cost",
    (round(COALESCE(so.net_shipping_cost, (0)::numeric), 2))::numeric(12,2) AS "Original Net Shipping Cost",
    round(
        CASE
            WHEN ((ii.carrier)::text = 'USPS Ground Advantage'::text) THEN 0.10
            WHEN (ii.net_shipping_cost = (0)::numeric) THEN (0)::numeric
            ELSE ((ii.shipment_actual_cost / ii.net_shipping_cost) - (1)::numeric)
        END, 2) AS "Markup %",
    so.third_party_account_number AS "Third Party Account #"
   FROM (public.invoice_items ii
     LEFT JOIN public.sales_orders so ON (((so.sales_order_number)::text = (ii.sales_order_number)::text)));


--
-- Name: vw_invoice_order_details_tab; Type: VIEW; Schema: public; Owner: -
--

CREATE VIEW public.vw_invoice_order_details_tab AS
 SELECT ii.job_number AS "Job Number",
    (ii.sales_order_number)::text AS "Sales Order Number",
    ii.order_type AS "Order Type",
    to_char(ii.date_order_placed, 'YYYY-MM-DD'::text) AS "Date Order Placed",
    to_char(ii.date_order_closed, 'YYYY-MM-DD'::text) AS "Date Order Closed",
    ii.carrier AS "Carrier",
    ii.product_sku AS "Product Sku",
    ii.product_name AS "Prodcut Name",
    ii.poster_size AS "Poster Size",
    ii.product_item_type AS "Product Item Type",
    ii.qty_ordered AS "Qty Ordered",
    ii.qty_shipped AS "Qty Shipped",
    ii.price_unit AS "Price Unit",
    ii.price_extended AS "Price Extended",
    ii.created_at
   FROM (public.invoice_items ii
     LEFT JOIN public.gov_docs_skus sk ON (((sk.sku)::text = (ii.product_sku)::text)))
  ORDER BY ii.sales_order_number, ii.product_sku;


--
-- Name: vw_job_order_status_printready_counts; Type: VIEW; Schema: public; Owner: -
--

CREATE VIEW public.vw_job_order_status_printready_counts AS
 SELECT job_number,
    count(*) AS total_orders,
    count(*) FILTER (WHERE ((status)::text = 'PRINT_READY'::text)) AS printready_orders,
    (count(*) = count(*) FILTER (WHERE ((status)::text = 'PRINT_READY'::text))) AS all_printready
   FROM public.siteflow_orders
  GROUP BY job_number;


--
-- Name: vw_order_details_w_palletization; Type: VIEW; Schema: public; Owner: -
--

CREATE VIEW public.vw_order_details_w_palletization AS
 SELECT ranked_items.job_number AS "Job Number",
    ranked_items.sales_order_number AS "Sales Order Number",
    ranked_items.order_type AS "Order Type",
    ranked_items.date_order_placed AS "Date Order Placed",
    ranked_items.date_order_closed AS "Date Order Closed",
    ranked_items.carrier AS "Carrier",
    ranked_items.product_sku AS "Product Sku",
        CASE
            WHEN (((ranked_items.carrier)::text = ANY (ARRAY['USPS MM'::text, 'USPS First Class Flat'::text])) AND (ranked_items.product_item_type = 'envelope'::public.invoice_items_product_item_type_enum)) THEN 'GovDocs 10x13 Envelope (USPS)'::character varying
            ELSE ranked_items.product_name
        END AS "Prodcut Name",
    ranked_items.poster_size AS "Poster Size",
    ranked_items.product_item_type AS "Product Item Type",
    ranked_items.qty_ordered AS "Qty Ordered",
    ranked_items.qty_shipped AS "Qty Shipped",
        CASE
            WHEN (((ranked_items.carrier)::text = ANY (ARRAY['USPS MM'::text, 'USPS First Class Flat'::text])) AND (ranked_items.product_item_type = 'envelope'::public.invoice_items_product_item_type_enum)) THEN 0.85
            ELSE ranked_items.price_unit
        END AS "Price Unit",
        CASE
            WHEN (((ranked_items.carrier)::text = ANY (ARRAY['USPS MM'::text, 'USPS First Class Flat'::text])) AND (ranked_items.product_item_type = 'envelope'::public.invoice_items_product_item_type_enum)) THEN 0.85
            ELSE ranked_items.price_extended
        END AS "Price Extended"
   FROM ( SELECT invoice_items.id,
            invoice_items.job_number,
            invoice_items.sales_order_number,
            invoice_items.order_type,
            invoice_items.date_order_placed,
            invoice_items.date_order_closed,
            invoice_items.date_last_shipment,
            invoice_items.carrier,
            invoice_items.third_party_account_number,
            invoice_items.product_sku,
            invoice_items.product_name,
            invoice_items.poster_size,
            invoice_items.product_item_type,
            invoice_items.qty_ordered,
            invoice_items.qty_shipped,
            invoice_items.sheets,
            invoice_items.price_unit,
            invoice_items.price_extended,
            invoice_items.is_duplex,
            invoice_items.shipment_actual_cost,
            invoice_items.net_shipping_cost,
            invoice_items.shipping_adjustments,
            invoice_items.created_at,
            invoice_items.updated_at,
            invoice_items.postback_file_name,
            invoice_items.insert_method,
            invoice_items.version,
            row_number() OVER (PARTITION BY invoice_items.sales_order_number, invoice_items.product_sku ORDER BY invoice_items.id) AS rn
           FROM public.invoice_items) ranked_items
  WHERE (ranked_items.rn = 1)
UNION ALL
 SELECT DISTINCT invoice_items.job_number AS "Job Number",
    invoice_items.sales_order_number AS "Sales Order Number",
    invoice_items.order_type AS "Order Type",
    invoice_items.date_order_placed AS "Date Order Placed",
    invoice_items.date_order_closed AS "Date Order Closed",
    invoice_items.carrier AS "Carrier",
    'GOVD-PALLETIZATION'::text AS "Product Sku",
    'GovDocs Palletization Fee'::text AS "Prodcut Name",
    'N/A'::text AS "Poster Size",
    'palletization'::public.invoice_items_product_item_type_enum AS "Product Item Type",
    1 AS "Qty Ordered",
    1 AS "Qty Shipped",
    0.05 AS "Price Unit",
    0.05 AS "Price Extended"
   FROM public.invoice_items
  WHERE (((invoice_items.carrier)::text = ANY (ARRAY['USPS MM'::text, 'USPS First Class Flat'::text])) AND ((invoice_items.job_number)::text ~~ '%GOVDOCU-%'::text))
  ORDER BY 2, 7;


--
-- Name: vw_returns_report; Type: VIEW; Schema: public; Owner: -
--

CREATE VIEW public.vw_returns_report AS
 SELECT return_date AS "Return Date",
    ''::text AS "Invoice Date",
    sales_order_number AS "Sales Order",
    carrier AS "Carrier",
    return_reason AS "Return reason"
   FROM public.returns;


--
-- Name: vw_sales_orders_formatted; Type: VIEW; Schema: public; Owner: -
--

CREATE VIEW public.vw_sales_orders_formatted AS
 SELECT so.job_number AS "Job Number",
    (line_data.value ->> 'Sales Order #'::text) AS "Sales Order #",
    (line_data.value ->> 'Item'::text) AS "Item",
    (line_data.value ->> 'SKU'::text) AS "SKU",
    (line_data.value ->> 'Size'::text) AS "Size",
    (line_data.value ->> 'Media'::text) AS "Media",
    (line_data.value ->> 'Quantity'::text) AS "Quantity",
    (line_data.value ->> 'Ship Via'::text) AS "Ship Via",
    (line_data.value ->> 'Shipping Addressee'::text) AS "Shipping Addressee",
    (line_data.value ->> 'Shipping Attention'::text) AS "Shipping Attention",
    (line_data.value ->> 'Shipping Address 1'::text) AS "Shipping Address 1",
    (line_data.value ->> 'Shipping Address 2'::text) AS "Shipping Address 2",
    (line_data.value ->> 'Shipping City'::text) AS "Shipping City",
    (line_data.value ->> 'Shipping State/Province'::text) AS "Shipping State/Province",
    (line_data.value ->> 'Shipping Zip'::text) AS "Shipping Zip",
    (line_data.value ->> 'Shipping Country'::text) AS "Shipping Country",
    (line_data.value ->> 'Shipping Phone'::text) AS "Shipping Phone",
    (line_data.value ->> 'Transaction : Name (Internal Only)'::text) AS "Transaction : Name (Internal Only)",
    (line_data.value ->> '3rd Party Account #'::text) AS "3rd Party Account #",
    (line_data.value ->> 'Package Label ID'::text) AS "Package Label ID",
    (line_data.value ->> 'Poster Check Enabeled'::text) AS "Poster Check Enabeled",
    COALESCE(so.tracking_number, ((line_data.value ->> 'Tracking Number'::text))::character varying) AS "Tracking Number",
    COALESCE(so.poster_check_code, ((line_data.value ->> 'Poster Check Code'::text))::character varying) AS "Poster Check Code",
    (line_data.value ->> 'Transaction ID'::text) AS "Transaction ID",
    (line_data.value ->> 'Weight'::text) AS "Weight",
    (line_data.value ->> 'Custom Item Type (Internal Only)'::text) AS "Custom Item Type (Internal Only)",
    (line_data.value ->> 'Custom Service Type (Internal Only)'::text) AS "Custom Service Type (Internal Only)",
    (line_data.value ->> 'Custom Form'::text) AS "Custom Form"
   FROM ((public.sales_orders so
     JOIN public.order_headers oh ON ((so.order_header_id = oh.id)))
     CROSS JOIN LATERAL jsonb_array_elements(oh.raw_data) line_data(value))
  WHERE ((line_data.value ->> 'Sales Order #'::text) = (so.sales_order_number)::text)
  ORDER BY so.sales_order_number;


--
-- Name: vw_sales_orders_insert_and_ship_via; Type: VIEW; Schema: public; Owner: -
--

CREATE VIEW public.vw_sales_orders_insert_and_ship_via AS
 SELECT sales_order_number AS "Sales Order #",
    version AS "Version",
    insert_method AS "Insert Method",
    ship_via AS "Ship Via",
        CASE
            WHEN (((ship_via)::text = 'USPS MM'::text) AND ((insert_method)::text = 'machine'::text)) THEN 'mail_machine'::text
            WHEN (((ship_via)::text = 'USPS MM'::text) AND ((insert_method)::text = 'hand'::text)) THEN 'mail_hand'::text
            WHEN (((ship_via)::text <> 'USPS MM'::text) AND ((insert_method)::text = 'machine'::text)) THEN 'ship_machine'::text
            WHEN (((ship_via)::text <> 'USPS MM'::text) AND ((insert_method)::text = 'hand'::text)) THEN 'ship_hand'::text
            WHEN (((ship_via)::text <> 'USPS MM'::text) AND (insert_method IS NULL)) THEN 'ship_hand'::text
            WHEN (((ship_via)::text = 'USPS MM'::text) AND (insert_method IS NULL)) THEN 'mail_hand'::text
            ELSE NULL::text
        END AS ship_type,
        CASE
            WHEN (insert_method IS NULL) THEN 'hand'::character varying
            ELSE insert_method
        END AS insert_method,
    job_number
   FROM public.sales_orders;


--
-- Name: vw_ups_accessorial_fees; Type: VIEW; Schema: public; Owner: -
--

CREATE VIEW public.vw_ups_accessorial_fees AS
 SELECT invoice_number AS "Invoice Number",
    invoice_date AS "Invoice Date",
    tracking_number AS "Tracking Number",
    adjustment AS "Adjustment",
    original_address AS "Original Address",
    corrected_address AS "Corrected Address",
    reference_number_1 AS "Reference Number 1",
    published_charge AS "Published Charge",
        CASE
            WHEN ((adjustment)::text = ANY (ARRAY[('Residential/Commercial Adjustments'::character varying)::text, ('Undeliverable Returns'::character varying)::text])) THEN round((incentives * 0.50), 2)
            WHEN ((adjustment)::text = ANY (ARRAY[('Address Corrections'::character varying)::text, ('Shipping Charge Corrections'::character varying)::text])) THEN incentives
            ELSE incentives
        END AS "Incentives",
        CASE
            WHEN ((adjustment)::text = ANY (ARRAY[('Residential/Commercial Adjustments'::character varying)::text, ('Undeliverable Returns'::character varying)::text])) THEN round((published_charge - (abs(incentives) * 0.50)), 2)
            WHEN ((adjustment)::text = ANY (ARRAY[('Address Corrections'::character varying)::text, ('Shipping Charge Corrections'::character varying)::text])) THEN net_amount_due
            ELSE net_amount_due
        END AS "Net Amount Due",
    incentives AS "Original Incentives",
    net_amount_due AS "Original Net Amount Due"
   FROM public.ups_invoices
  WHERE ((customer_id = '2de921b4-ae53-4897-877e-979dc45f28c4'::uuid) AND (acknowledged = false) AND ((adjustment)::text = ANY (ARRAY[('Address Corrections'::character varying)::text, ('Residential/Commercial Adjustments'::character varying)::text, ('Undeliverable Returns'::character varying)::text, ('Shipping Charge Corrections'::character varying)::text])))
  ORDER BY adjustment, invoice_date DESC;


--
-- Name: gov_docs_pricing id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.gov_docs_pricing ALTER COLUMN id SET DEFAULT nextval('public.gov_docs_pricing_id_seq'::regclass);


--
-- Name: gov_docs_skus id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.gov_docs_skus ALTER COLUMN id SET DEFAULT nextval('public.gov_docs_skus_id_seq'::regclass);


--
-- Name: job_sequences id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.job_sequences ALTER COLUMN id SET DEFAULT nextval('public.job_sequences_id_seq'::regclass);


--
-- Name: migrations id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.migrations ALTER COLUMN id SET DEFAULT nextval('public.migrations_id_seq'::regclass);


--
-- Name: customers PK_133ec679a801fab5e070f73d3ea; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.customers
    ADD CONSTRAINT "PK_133ec679a801fab5e070f73d3ea" PRIMARY KEY (id);


--
-- Name: siteflow_webhook_events PK_15d7c6e2e707068e87ba13daf82; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.siteflow_webhook_events
    ADD CONSTRAINT "PK_15d7c6e2e707068e87ba13daf82" PRIMARY KEY (id);


--
-- Name: siteflow_orders PK_17e0b95766680e3a72a5310794d; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.siteflow_orders
    ADD CONSTRAINT "PK_17e0b95766680e3a72a5310794d" PRIMARY KEY (id);


--
-- Name: jobs PK_24ccfb318de664ef21087d9959f; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.jobs
    ADD CONSTRAINT "PK_24ccfb318de664ef21087d9959f" PRIMARY KEY (job_number);


--
-- Name: order_versions PK_28328333ed61e1c7e0a29f8ad0f; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.order_versions
    ADD CONSTRAINT "PK_28328333ed61e1c7e0a29f8ad0f" PRIMARY KEY (id);


--
-- Name: order_headers PK_35fa545b5a94041d018271c2e9d; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.order_headers
    ADD CONSTRAINT "PK_35fa545b5a94041d018271c2e9d" PRIMARY KEY (id);


--
-- Name: siteflow_batches PK_4e1d041c27cc21b2f59cf1928c9; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.siteflow_batches
    ADD CONSTRAINT "PK_4e1d041c27cc21b2f59cf1928c9" PRIMARY KEY (id);


--
-- Name: job_shipping_summaries PK_4f927acb5f8f0c34d6d7e9cd87e; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.job_shipping_summaries
    ADD CONSTRAINT "PK_4f927acb5f8f0c34d6d7e9cd87e" PRIMARY KEY (id);


--
-- Name: sales_orders PK_5328297e067ca929fbe7cf989dd; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.sales_orders
    ADD CONSTRAINT "PK_5328297e067ca929fbe7cf989dd" PRIMARY KEY (id);


--
-- Name: invoice_items PK_53b99f9e0e2945e69de1a12b75a; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.invoice_items
    ADD CONSTRAINT "PK_53b99f9e0e2945e69de1a12b75a" PRIMARY KEY (id);


--
-- Name: order_lines PK_627dcd7f1d707de4df241b2da6b; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.order_lines
    ADD CONSTRAINT "PK_627dcd7f1d707de4df241b2da6b" PRIMARY KEY (id);


--
-- Name: shipments PK_6deda4532ac542a93eab214b564; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.shipments
    ADD CONSTRAINT "PK_6deda4532ac542a93eab214b564" PRIMARY KEY (id);


--
-- Name: job_sequences PK_74562a5e90fff4898426a86bac4; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.job_sequences
    ADD CONSTRAINT "PK_74562a5e90fff4898426a86bac4" PRIMARY KEY (id);


--
-- Name: gov_docs_pricing PK_8615c0c573b26bdbb2d89d260f9; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.gov_docs_pricing
    ADD CONSTRAINT "PK_8615c0c573b26bdbb2d89d260f9" PRIMARY KEY (id);


--
-- Name: migrations PK_8c82d7f526340ab734260ea46be; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.migrations
    ADD CONSTRAINT "PK_8c82d7f526340ab734260ea46be" PRIMARY KEY (id);


--
-- Name: gov_docs_skus PK_99a8e4f75cbef9a9a28ae4ffefc; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.gov_docs_skus
    ADD CONSTRAINT "PK_99a8e4f75cbef9a9a28ae4ffefc" PRIMARY KEY (id);


--
-- Name: users PK_a3ffb1c0c8416b9fc6f907b7433; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.users
    ADD CONSTRAINT "PK_a3ffb1c0c8416b9fc6f907b7433" PRIMARY KEY (id);


--
-- Name: app_configurations PK_app_configurations; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.app_configurations
    ADD CONSTRAINT "PK_app_configurations" PRIMARY KEY (id);


--
-- Name: pace_item_templates PK_be7f4c099c50a188223cf8e19cd; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.pace_item_templates
    ADD CONSTRAINT "PK_be7f4c099c50a188223cf8e19cd" PRIMARY KEY (code);


--
-- Name: job_parts PK_bf9a264f48a33e01817b74efd33; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.job_parts
    ADD CONSTRAINT "PK_bf9a264f48a33e01817b74efd33" PRIMARY KEY (id);


--
-- Name: job_items PK_c54c5b381767fa542473787afe4; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.job_items
    ADD CONSTRAINT "PK_c54c5b381767fa542473787afe4" PRIMARY KEY (id);


--
-- Name: shipping_audit_logs PK_e4d579a7517470c3e69e2bc682b; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.shipping_audit_logs
    ADD CONSTRAINT "PK_e4d579a7517470c3e69e2bc682b" PRIMARY KEY (id);


--
-- Name: api_integration_logs PK_e72971457447e927bf7c3194ef8; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.api_integration_logs
    ADD CONSTRAINT "PK_e72971457447e927bf7c3194ef8" PRIMARY KEY (id);


--
-- Name: siteflow_buckets PK_edad38dc60145a389bf8c75870e; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.siteflow_buckets
    ADD CONSTRAINT "PK_edad38dc60145a389bf8c75870e" PRIMARY KEY (_id);


--
-- Name: postback_files PK_fb710b7f5f9c30e84b5308a1cd6; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.postback_files
    ADD CONSTRAINT "PK_fb710b7f5f9c30e84b5308a1cd6" PRIMARY KEY (id);


--
-- Name: update_orders PK_fd3a4ea30d4c086ec665bfabdc6; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.update_orders
    ADD CONSTRAINT "PK_fd3a4ea30d4c086ec665bfabdc6" PRIMARY KEY (id);


--
-- Name: order_assets PK_fd92258f6bd075af0af1eff980c; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.order_assets
    ADD CONSTRAINT "PK_fd92258f6bd075af0af1eff980c" PRIMARY KEY (id);


--
-- Name: permissions PK_permissions_id; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.permissions
    ADD CONSTRAINT "PK_permissions_id" PRIMARY KEY (id);


--
-- Name: return_reasons PK_return_reasons; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.return_reasons
    ADD CONSTRAINT "PK_return_reasons" PRIMARY KEY (id);


--
-- Name: returns PK_returns; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.returns
    ADD CONSTRAINT "PK_returns" PRIMARY KEY (id);


--
-- Name: role_permissions PK_role_permissions_id; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.role_permissions
    ADD CONSTRAINT "PK_role_permissions_id" PRIMARY KEY (id);


--
-- Name: ups_invoices PK_ups_invoices; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.ups_invoices
    ADD CONSTRAINT "PK_ups_invoices" PRIMARY KEY (id);


--
-- Name: siteflow_batches UQ_197a5168b86eddebf06466432cc; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.siteflow_batches
    ADD CONSTRAINT "UQ_197a5168b86eddebf06466432cc" UNIQUE (bucket_id);


--
-- Name: siteflow_orders UQ_7e5a288548703fc0803d9be1f8f; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.siteflow_orders
    ADD CONSTRAINT "UQ_7e5a288548703fc0803d9be1f8f" UNIQUE (sales_order_number);


--
-- Name: customers UQ_acd5656a9fa7cf04125f0848165; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.customers
    ADD CONSTRAINT "UQ_acd5656a9fa7cf04125f0848165" UNIQUE (customer_code);


--
-- Name: siteflow_orders UQ_ae9544b3fc11c1639d2f55a3601; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.siteflow_orders
    ADD CONSTRAINT "UQ_ae9544b3fc11c1639d2f55a3601" UNIQUE (source_order_id);


--
-- Name: gov_docs_skus UQ_d01968f2303942b731d77021192; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.gov_docs_skus
    ADD CONSTRAINT "UQ_d01968f2303942b731d77021192" UNIQUE (sku);


--
-- Name: shipments UQ_e148d569550cfa0295ccf237066; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.shipments
    ADD CONSTRAINT "UQ_e148d569550cfa0295ccf237066" UNIQUE (tracking_number);


--
-- Name: update_orders UQ_e357c32ab3b6ebd059138fa2525; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.update_orders
    ADD CONSTRAINT "UQ_e357c32ab3b6ebd059138fa2525" UNIQUE (sales_order_number);


--
-- Name: sales_orders UQ_e911bd6099d1898c19ed40fd95c; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.sales_orders
    ADD CONSTRAINT "UQ_e911bd6099d1898c19ed40fd95c" UNIQUE (sales_order_number);


--
-- Name: order_headers UQ_ecb210861d4527df810ce8192a7; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.order_headers
    ADD CONSTRAINT "UQ_ecb210861d4527df810ce8192a7" UNIQUE (job_id);


--
-- Name: users UQ_fe0bb3f6520ee0469504521e710; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.users
    ADD CONSTRAINT "UQ_fe0bb3f6520ee0469504521e710" UNIQUE (username);


--
-- Name: permissions UQ_permissions_name; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.permissions
    ADD CONSTRAINT "UQ_permissions_name" UNIQUE (name);


--
-- Name: activity_logs pk_activity_logs; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.activity_logs
    ADD CONSTRAINT pk_activity_logs PRIMARY KEY (id);


--
-- Name: sales_order_errors sales_order_errors_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.sales_order_errors
    ADD CONSTRAINT sales_order_errors_pkey PRIMARY KEY (id);


--
-- Name: IDX_15002d8d0dc09216af1c71e79b; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX "IDX_15002d8d0dc09216af1c71e79b" ON public.sales_orders USING btree (job_number);


--
-- Name: IDX_1c895f8496f0713a90c2e2e348; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX "IDX_1c895f8496f0713a90c2e2e348" ON public.update_orders USING btree (is_selected);


--
-- Name: IDX_25d500615f5eaf9d49e5cb280c; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX "IDX_25d500615f5eaf9d49e5cb280c" ON public.shipments USING btree (job_number);


--
-- Name: IDX_2e3dc84ba06afb021729f3b569; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX "IDX_2e3dc84ba06afb021729f3b569" ON public.shipments USING btree (ship_date);


--
-- Name: IDX_4568c9fc36e06c550c9cacc26f; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX "IDX_4568c9fc36e06c550c9cacc26f" ON public.update_orders USING btree (status);


--
-- Name: IDX_491219e50200b259b8f2663056; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX "IDX_491219e50200b259b8f2663056" ON public.shipments USING btree (ship_date, sales_order_number);


--
-- Name: IDX_55255978a052dbce8a36c0a3ed; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX "IDX_55255978a052dbce8a36c0a3ed" ON public.shipping_audit_logs USING btree (job_number);


--
-- Name: IDX_817f873031eaf1f8be599394a1; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX "IDX_817f873031eaf1f8be599394a1" ON public.sales_orders USING btree (created_date);


--
-- Name: IDX_833cecd00e1b44e8027f4b11ad; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX "IDX_833cecd00e1b44e8027f4b11ad" ON public.shipments USING btree (sales_order_number, tracking_number);


--
-- Name: IDX_87ea8be90fd3cf08e1b3457b20; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX "IDX_87ea8be90fd3cf08e1b3457b20" ON public.order_assets USING btree ("orderId");


--
-- Name: IDX_8d4b5c50d4d270731c7c227d08; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX "IDX_8d4b5c50d4d270731c7c227d08" ON public.update_orders USING btree (version);


--
-- Name: IDX_952b159407f0c3fcc659eec045; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX "IDX_952b159407f0c3fcc659eec045" ON public.shipments USING btree (sales_order_number);


--
-- Name: IDX_989740f5c96be92fd5d29c5349; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX "IDX_989740f5c96be92fd5d29c5349" ON public.shipments USING btree (shipment_id);


--
-- Name: IDX_9af7d43703f16f9e51db693679; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX "IDX_9af7d43703f16f9e51db693679" ON public.sales_orders USING btree (status);


--
-- Name: IDX_9f3f3404a8b88f945def8092f3; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX "IDX_9f3f3404a8b88f945def8092f3" ON public.order_assets USING btree (sku);


--
-- Name: IDX_app_configurations_config_key; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX "IDX_app_configurations_config_key" ON public.app_configurations USING btree (config_key);


--
-- Name: IDX_b117c8ef6e33423a610bce1025; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX "IDX_b117c8ef6e33423a610bce1025" ON public.shipping_audit_logs USING btree (audit_type, changed_at);


--
-- Name: IDX_b3df3ca5a0121b85e6b076dd1c; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX "IDX_b3df3ca5a0121b85e6b076dd1c" ON public.order_assets USING btree (processing_attempt_id);


--
-- Name: IDX_b63b5b384ac1ef6c555357bc3c; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX "IDX_b63b5b384ac1ef6c555357bc3c" ON public.shipping_audit_logs USING btree (sales_order_number, changed_at);


--
-- Name: IDX_bf0f6e120206f7c2458a801ad5; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX "IDX_bf0f6e120206f7c2458a801ad5" ON public.shipping_audit_logs USING btree (job_number, audit_type);


--
-- Name: IDX_cb51aedfc764c1865a9924eeb2; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX "IDX_cb51aedfc764c1865a9924eeb2" ON public.shipping_audit_logs USING btree (sales_order_number);


--
-- Name: IDX_e148d569550cfa0295ccf23706; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX "IDX_e148d569550cfa0295ccf23706" ON public.shipments USING btree (tracking_number);


--
-- Name: IDX_e357c32ab3b6ebd059138fa252; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX "IDX_e357c32ab3b6ebd059138fa252" ON public.update_orders USING btree (sales_order_number);


--
-- Name: IDX_e911bd6099d1898c19ed40fd95; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX "IDX_e911bd6099d1898c19ed40fd95" ON public.sales_orders USING btree (sales_order_number);


--
-- Name: IDX_ea822b12c7ba778ada79a579dc; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX "IDX_ea822b12c7ba778ada79a579dc" ON public.shipping_audit_logs USING btree (audit_type);


--
-- Name: IDX_invoice_items_created_at; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX "IDX_invoice_items_created_at" ON public.invoice_items USING btree (created_at);


--
-- Name: IDX_jobs_status_completed_date; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX "IDX_jobs_status_completed_date" ON public.jobs USING btree (status, completed_date);


--
-- Name: IDX_jobs_status_customer_created; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX "IDX_jobs_status_customer_created" ON public.jobs USING btree (status, customer_code, created_date);


--
-- Name: IDX_jobs_with_order_counts_job_number; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX "IDX_jobs_with_order_counts_job_number" ON public.jobs_with_order_counts USING btree (job_number);


--
-- Name: IDX_jobs_with_order_counts_status_customer; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX "IDX_jobs_with_order_counts_status_customer" ON public.jobs_with_order_counts USING btree (status, customer_code);


--
-- Name: IDX_return_reasons_category; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX "IDX_return_reasons_category" ON public.return_reasons USING btree (category);


--
-- Name: IDX_return_reasons_is_active; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX "IDX_return_reasons_is_active" ON public.return_reasons USING btree (is_active);


--
-- Name: IDX_return_reasons_reason_text; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX "IDX_return_reasons_reason_text" ON public.return_reasons USING btree (reason_text);


--
-- Name: IDX_return_reasons_usage_count; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX "IDX_return_reasons_usage_count" ON public.return_reasons USING btree (usage_count);


--
-- Name: IDX_returns_report_status; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX "IDX_returns_report_status" ON public.returns USING btree (report_status);


--
-- Name: IDX_returns_return_date; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX "IDX_returns_return_date" ON public.returns USING btree (return_date);


--
-- Name: IDX_returns_sales_order_number; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX "IDX_returns_sales_order_number" ON public.returns USING btree (sales_order_number);


--
-- Name: IDX_role_permissions_unique; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX "IDX_role_permissions_unique" ON public.role_permissions USING btree (role, permission);


--
-- Name: IDX_sales_order_errors_department; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX "IDX_sales_order_errors_department" ON public.sales_order_errors USING btree (department);


--
-- Name: IDX_sales_order_errors_error_type; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX "IDX_sales_order_errors_error_type" ON public.sales_order_errors USING btree (error_type);


--
-- Name: IDX_sales_order_errors_occurred_at; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX "IDX_sales_order_errors_occurred_at" ON public.sales_order_errors USING btree (occurred_at);


--
-- Name: IDX_sales_order_errors_sales_order_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX "IDX_sales_order_errors_sales_order_id" ON public.sales_order_errors USING btree (sales_order_id);


--
-- Name: IDX_sales_order_errors_severity; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX "IDX_sales_order_errors_severity" ON public.sales_order_errors USING btree (severity);


--
-- Name: IDX_sales_orders_job_version; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX "IDX_sales_orders_job_version" ON public.sales_orders USING btree (job_number, version);


--
-- Name: IDX_sales_orders_version; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX "IDX_sales_orders_version" ON public.sales_orders USING btree (version);


--
-- Name: IDX_shipments_address_state; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX "IDX_shipments_address_state" ON public.shipments USING gin (((address_to -> 'state'::text)));


--
-- Name: IDX_shipments_costs; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX "IDX_shipments_costs" ON public.shipments USING btree (negotiated_cost, published_cost);


--
-- Name: IDX_shipments_created_date_job; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX "IDX_shipments_created_date_job" ON public.shipments USING btree (created_date, job_number);


--
-- Name: IDX_shipments_date_carrier_service; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX "IDX_shipments_date_carrier_service" ON public.shipments USING btree (ship_date, carrier_code, carrier_service);


--
-- Name: IDX_shipments_job_number; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX "IDX_shipments_job_number" ON public.shipments USING btree (job_number);


--
-- Name: IDX_shipments_negotiated_cost_not_null; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX "IDX_shipments_negotiated_cost_not_null" ON public.shipments USING btree (ship_date, negotiated_cost) WHERE (negotiated_cost IS NOT NULL);


--
-- Name: IDX_shipments_sales_order; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX "IDX_shipments_sales_order" ON public.shipments USING btree (sales_order_number);


--
-- Name: IDX_shipments_sales_order_number; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX "IDX_shipments_sales_order_number" ON public.shipments USING btree (sales_order_number);


--
-- Name: IDX_shipments_sales_order_tracking; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX "IDX_shipments_sales_order_tracking" ON public.shipments USING btree (sales_order_number, tracking_number);


--
-- Name: IDX_shipments_ship_date; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX "IDX_shipments_ship_date" ON public.shipments USING btree (ship_date);


--
-- Name: IDX_shipments_ship_date_sales_order_number; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX "IDX_shipments_ship_date_sales_order_number" ON public.shipments USING btree (ship_date, sales_order_number);


--
-- Name: IDX_shipments_shipment_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX "IDX_shipments_shipment_id" ON public.shipments USING btree (shipment_id);


--
-- Name: IDX_shipments_state_date; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX "IDX_shipments_state_date" ON public.shipments USING btree (upper((address_to ->> 'state'::text)), ship_date);


--
-- Name: IDX_siteflow_batches_bucket_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX "IDX_siteflow_batches_bucket_id" ON public.siteflow_batches USING btree (bucket_id);


--
-- Name: IDX_siteflow_batches_job_number; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX "IDX_siteflow_batches_job_number" ON public.siteflow_batches USING btree (job_number);


--
-- Name: IDX_siteflow_batches_main_batch_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX "IDX_siteflow_batches_main_batch_id" ON public.siteflow_batches USING btree (main_batch_id);


--
-- Name: IDX_ups_invoices_account_number; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX "IDX_ups_invoices_account_number" ON public.ups_invoices USING btree (account_number);


--
-- Name: IDX_ups_invoices_customer_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX "IDX_ups_invoices_customer_id" ON public.ups_invoices USING btree (customer_id);


--
-- Name: IDX_ups_invoices_invoice_date; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX "IDX_ups_invoices_invoice_date" ON public.ups_invoices USING btree (invoice_date);


--
-- Name: IDX_ups_invoices_invoice_number; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX "IDX_ups_invoices_invoice_number" ON public.ups_invoices USING btree (invoice_number);


--
-- Name: IDX_ups_invoices_invoice_tracking; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX "IDX_ups_invoices_invoice_tracking" ON public.ups_invoices USING btree (invoice_number, tracking_number);


--
-- Name: IDX_ups_invoices_invoice_tracking_unique; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX "IDX_ups_invoices_invoice_tracking_unique" ON public.ups_invoices USING btree (invoice_number, tracking_number);


--
-- Name: IDX_ups_invoices_tracking_adjustment; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX "IDX_ups_invoices_tracking_adjustment" ON public.ups_invoices USING btree (tracking_number, adjustment);


--
-- Name: IDX_ups_invoices_tracking_number; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX "IDX_ups_invoices_tracking_number" ON public.ups_invoices USING btree (tracking_number);


--
-- Name: UQ_siteflow_batches_batch_id; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX "UQ_siteflow_batches_batch_id" ON public.siteflow_batches USING btree (batch_id);


--
-- Name: idx_activity_logs_activity_type; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_activity_logs_activity_type ON public.activity_logs USING btree (activity_type);


--
-- Name: idx_activity_logs_created_at; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_activity_logs_created_at ON public.activity_logs USING btree (created_at);


--
-- Name: idx_activity_logs_entity_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_activity_logs_entity_id ON public.activity_logs USING btree (entity_id);


--
-- Name: idx_activity_logs_entity_type; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_activity_logs_entity_type ON public.activity_logs USING btree (entity_type);


--
-- Name: order_lines FK_003f8eae6bcca3ee57a627a2c6d; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.order_lines
    ADD CONSTRAINT "FK_003f8eae6bcca3ee57a627a2c6d" FOREIGN KEY (component_sku) REFERENCES public.gov_docs_skus(sku);


--
-- Name: sales_orders FK_15002d8d0dc09216af1c71e79b7; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.sales_orders
    ADD CONSTRAINT "FK_15002d8d0dc09216af1c71e79b7" FOREIGN KEY (job_number) REFERENCES public.jobs(job_number);


--
-- Name: jobs FK_1cbd1d810012939680ff59bba79; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.jobs
    ADD CONSTRAINT "FK_1cbd1d810012939680ff59bba79" FOREIGN KEY (customer_code) REFERENCES public.customers(customer_code);


--
-- Name: order_versions FK_516b296b20b850e72143ee535a2; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.order_versions
    ADD CONSTRAINT "FK_516b296b20b850e72143ee535a2" FOREIGN KEY (sales_order_number) REFERENCES public.sales_orders(sales_order_number);


--
-- Name: job_shipping_summaries FK_7658b8657b479bb93a8dea468b6; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.job_shipping_summaries
    ADD CONSTRAINT "FK_7658b8657b479bb93a8dea468b6" FOREIGN KEY (job_number) REFERENCES public.jobs(job_number);


--
-- Name: siteflow_orders FK_7e5a288548703fc0803d9be1f8f; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.siteflow_orders
    ADD CONSTRAINT "FK_7e5a288548703fc0803d9be1f8f" FOREIGN KEY (sales_order_number) REFERENCES public.sales_orders(sales_order_number) ON UPDATE CASCADE;


--
-- Name: job_parts FK_85cfc53b28fad1ee6a6a1c0b147; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.job_parts
    ADD CONSTRAINT "FK_85cfc53b28fad1ee6a6a1c0b147" FOREIGN KEY (job_number) REFERENCES public.jobs(job_number);


--
-- Name: order_lines FK_86071bfe11f69961e63fa04c987; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.order_lines
    ADD CONSTRAINT "FK_86071bfe11f69961e63fa04c987" FOREIGN KEY (sales_order_number) REFERENCES public.sales_orders(sales_order_number) ON UPDATE CASCADE;


--
-- Name: sales_orders FK_8b70a1febc7f1de220161af9e2e; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.sales_orders
    ADD CONSTRAINT "FK_8b70a1febc7f1de220161af9e2e" FOREIGN KEY (customer_code) REFERENCES public.customers(customer_code);


--
-- Name: shipments FK_952b159407f0c3fcc659eec0458; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.shipments
    ADD CONSTRAINT "FK_952b159407f0c3fcc659eec0458" FOREIGN KEY (sales_order_number) REFERENCES public.sales_orders(sales_order_number) ON UPDATE CASCADE;


--
-- Name: sales_orders FK_a745e8f042fe9fe2334366846c5; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.sales_orders
    ADD CONSTRAINT "FK_a745e8f042fe9fe2334366846c5" FOREIGN KEY (order_header_id) REFERENCES public.order_headers(id);


--
-- Name: job_items FK_aa292dd3a0a586327bac35f68ed; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.job_items
    ADD CONSTRAINT "FK_aa292dd3a0a586327bac35f68ed" FOREIGN KEY (job_number) REFERENCES public.jobs(job_number);


--
-- Name: siteflow_orders FK_ac50cecef8c7a87137e672a3b1c; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.siteflow_orders
    ADD CONSTRAINT "FK_ac50cecef8c7a87137e672a3b1c" FOREIGN KEY (batch_id) REFERENCES public.siteflow_batches(id);


--
-- Name: siteflow_orders FK_b867ba0c7fc1928675fd0daafb4; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.siteflow_orders
    ADD CONSTRAINT "FK_b867ba0c7fc1928675fd0daafb4" FOREIGN KEY (job_number) REFERENCES public.jobs(job_number);


--
-- Name: users FK_c7bc1ffb56c570f42053fa7503b; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.users
    ADD CONSTRAINT "FK_c7bc1ffb56c570f42053fa7503b" FOREIGN KEY (customer_id) REFERENCES public.customers(id);


--
-- Name: order_headers FK_d9fb20bd3e35e10a8ac2e08bffa; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.order_headers
    ADD CONSTRAINT "FK_d9fb20bd3e35e10a8ac2e08bffa" FOREIGN KEY (customer_code) REFERENCES public.customers(customer_code);


--
-- Name: order_headers FK_ecb210861d4527df810ce8192a7; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.order_headers
    ADD CONSTRAINT "FK_ecb210861d4527df810ce8192a7" FOREIGN KEY (job_id) REFERENCES public.jobs(job_number);


--
-- Name: returns FK_returns_sales_order_number; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.returns
    ADD CONSTRAINT "FK_returns_sales_order_number" FOREIGN KEY (sales_order_number) REFERENCES public.sales_orders(sales_order_number) ON DELETE CASCADE;


--
-- Name: sales_order_errors FK_sales_order_errors_sales_order_id; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.sales_order_errors
    ADD CONSTRAINT "FK_sales_order_errors_sales_order_id" FOREIGN KEY (sales_order_id) REFERENCES public.sales_orders(id) NOT VALID;


--
-- Name: ups_invoices FK_ups_invoices_customer; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.ups_invoices
    ADD CONSTRAINT "FK_ups_invoices_customer" FOREIGN KEY (customer_id) REFERENCES public.customers(id);


--
-- PostgreSQL database dump complete
--

\unrestrict bdxvILrvn8vaYpGBJCNfFdmhy6od7M6wIpIG2q48OXYvdkzxLdKImtvJIqLZDwS

