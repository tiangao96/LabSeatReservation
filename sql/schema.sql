-- ============================================================================
-- lab-reservation-system schema (DDL only)
-- Exported from the live MariaDB 10.5 instance (mysqldump --no-data) and cleaned up; identical to the production schema.
-- Compatible with MySQL 8.x and MariaDB 10.5 (charset utf8mb4, collations utf8mb4_unicode_ci and utf8mb4_bin,
--       no MySQL 8 specific utf8mb4_0900_* collations)
-- Usage: mysql -u<user> -p <db> < sql/schema.sql, then import the seed data from sql/data.sql
-- ============================================================================

/*!40101 SET @OLD_CHARACTER_SET_CLIENT=@@CHARACTER_SET_CLIENT */;
/*!40101 SET @OLD_CHARACTER_SET_RESULTS=@@CHARACTER_SET_RESULTS */;
/*!40101 SET @OLD_COLLATION_CONNECTION=@@COLLATION_CONNECTION */;
/*!40101 SET NAMES utf8mb4 */;
/*!40103 SET @OLD_TIME_ZONE=@@TIME_ZONE */;
/*!40103 SET TIME_ZONE='+00:00' */;
/*!40014 SET @OLD_UNIQUE_CHECKS=@@UNIQUE_CHECKS, UNIQUE_CHECKS=0 */;
/*!40014 SET @OLD_FOREIGN_KEY_CHECKS=@@FOREIGN_KEY_CHECKS, FOREIGN_KEY_CHECKS=0 */;
/*!40101 SET @OLD_SQL_MODE=@@SQL_MODE, SQL_MODE='NO_AUTO_VALUE_ON_ZERO' */;
/*!40111 SET @OLD_SQL_NOTES=@@SQL_NOTES, SQL_NOTES=0 */;
DROP TABLE IF EXISTS `audit_log`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!40101 SET character_set_client = utf8 */;
CREATE TABLE `audit_log` (
  `id` bigint(20) NOT NULL AUTO_INCREMENT COMMENT 'Primary key, auto increment',
  `nano_id` varchar(21) CHARACTER SET utf8mb4 COLLATE utf8mb4_bin NOT NULL COMMENT 'External business identifier (NanoId)',
  `user_id` bigint(20) DEFAULT NULL COMMENT 'Acting user (NULL when there is no principal, e.g. a failed login)',
  `username` varchar(64) DEFAULT NULL COMMENT 'Acting user name, denormalised; for failed logins the attempted name',
  `dept_id` bigint(20) DEFAULT NULL COMMENT 'Department of the acting user, denormalised',
  `module` varchar(32) NOT NULL COMMENT 'Module: user/role/menu/dept/permission/lab/workstation/equipment/auth',
  `action` varchar(32) NOT NULL COMMENT 'Action: create/update/delete/assign/occupy/release/login/logout/refresh/import',
  `description` varchar(128) DEFAULT NULL COMMENT 'Human-readable description of the operation',
  `target_id` varchar(64) DEFAULT NULL COMMENT 'nanoId of the target resource, taken from the path',
  `http_method` varchar(10) DEFAULT NULL COMMENT 'HTTP method: GET/POST/PUT/DELETE',
  `request_uri` varchar(255) DEFAULT NULL COMMENT 'Request URI',
  `ip` varchar(64) DEFAULT NULL COMMENT 'Client IP, proxy chain resolved',
  `user_agent` varchar(255) DEFAULT NULL COMMENT 'User-Agent',
  `params` text DEFAULT NULL COMMENT 'Request parameters as JSON; password, token and similar fields are masked and the payload is truncated to 2000 characters',
  `result` varchar(16) NOT NULL COMMENT 'Result: SUCCESS or FAIL',
  `error_msg` text DEFAULT NULL COMMENT 'Exception message, set when result = FAIL',
  `duration_ms` int(11) DEFAULT NULL COMMENT 'Duration in milliseconds',
  `create_time` datetime NOT NULL COMMENT 'Recorded at, set by the application',
  PRIMARY KEY (`id`),
  UNIQUE KEY `uk_audit_log_nano_id` (`nano_id`),
  KEY `idx_audit_log_user_id` (`user_id`),
  KEY `idx_audit_log_module` (`module`),
  KEY `idx_audit_log_create_time` (`create_time`),
  KEY `idx_audit_log_result` (`result`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='Audit log of operations, append-only';
/*!40101 SET character_set_client = @saved_cs_client */;
DROP TABLE IF EXISTS `core_dept`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!40101 SET character_set_client = utf8 */;
CREATE TABLE `core_dept` (
  `name` varchar(64) NOT NULL COMMENT 'Department name',
  `code` varchar(32) DEFAULT NULL COMMENT 'Department code',
  `dept_type` varchar(20) DEFAULT NULL COMMENT 'Department type',
  `phone` varchar(20) DEFAULT NULL COMMENT 'Department phone',
  `email` varchar(64) DEFAULT NULL COMMENT 'Department e-mail',
  `status` tinyint(1) DEFAULT NULL COMMENT 'Department status',
  `description` text DEFAULT NULL COMMENT 'Department description',
  `parent_id` bigint(20) DEFAULT NULL COMMENT 'Parent department',
  `lead_id` bigint(20) DEFAULT NULL COMMENT 'Department head (user)',
  `level` int(11) DEFAULT NULL COMMENT 'Depth of the department in the tree',
  `path` varchar(500) DEFAULT NULL COMMENT 'Department path',
  `dingtalk_dept_id` varchar(64) DEFAULT NULL COMMENT 'DingTalk department id',
  `wecom_dept_id` varchar(64) DEFAULT NULL COMMENT 'WeCom department id',
  `feishu_dept_id` varchar(128) DEFAULT NULL COMMENT 'Feishu department id',
  `id` bigint(20) NOT NULL AUTO_INCREMENT COMMENT 'Primary key, auto increment',
  `nano_id` varchar(21) CHARACTER SET utf8mb4 COLLATE utf8mb4_bin NOT NULL COMMENT 'External business identifier (NanoId)',
  `sort` int(11) DEFAULT NULL COMMENT 'Sort order',
  `is_deleted` tinyint(1) DEFAULT NULL COMMENT 'Soft-delete flag',
  `sys_create_datetime` datetime DEFAULT current_timestamp() COMMENT 'Created at',
  `sys_update_datetime` datetime DEFAULT current_timestamp() COMMENT 'Updated at',
  `sys_creator_id` bigint(20) DEFAULT NULL COMMENT 'Creator (logical FK to core_user)',
  `sys_modifier_id` bigint(20) DEFAULT NULL COMMENT 'Last modifier (logical FK to core_user)',
  `sys_dept_id` bigint(20) DEFAULT NULL COMMENT 'Owning department (logical FK to core_dept)',
  PRIMARY KEY (`id`),
  UNIQUE KEY `uk_core_dept_nano_id` (`nano_id`),
  UNIQUE KEY `uk_core_dept_code` (`code`,`is_deleted`),
  KEY `idx_core_dept_parent_id` (`parent_id`),
  KEY `idx_core_dept_path` (`path`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
/*!40101 SET character_set_client = @saved_cs_client */;
DROP TABLE IF EXISTS `core_mentor_group`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!40101 SET character_set_client = utf8 */;
CREATE TABLE `core_mentor_group` (
  `name` varchar(64) NOT NULL COMMENT 'Mentor group name',
  `code` varchar(32) DEFAULT NULL COMMENT 'Mentor group code',
  `phone` varchar(20) DEFAULT NULL COMMENT 'Contact phone',
  `email` varchar(64) DEFAULT NULL COMMENT 'E-mail',
  `status` tinyint(1) DEFAULT NULL COMMENT 'Status',
  `description` text DEFAULT NULL COMMENT 'Description',
  `parent_id` bigint(20) DEFAULT NULL COMMENT 'Parent node',
  `lead_id` bigint(20) DEFAULT NULL COMMENT 'Owner (lead) user',
  `level` int(11) DEFAULT NULL COMMENT 'Depth: 1 faculty, 2 department, 3 mentor group; at most three levels',
  `path` varchar(500) DEFAULT NULL COMMENT 'Path',
  `id` bigint(20) NOT NULL AUTO_INCREMENT COMMENT 'Primary key, auto increment',
  `nano_id` varchar(21) CHARACTER SET utf8mb4 COLLATE utf8mb4_bin NOT NULL COMMENT 'External business identifier (NanoId)',
  `sort` int(11) DEFAULT NULL COMMENT 'Sort order',
  `is_deleted` tinyint(1) DEFAULT NULL COMMENT 'Soft-delete flag',
  `sys_create_datetime` datetime DEFAULT current_timestamp() COMMENT 'Created at',
  `sys_update_datetime` datetime DEFAULT current_timestamp() COMMENT 'Updated at',
  `sys_creator_id` bigint(20) DEFAULT NULL COMMENT 'Creator (logical FK to core_user)',
  `sys_modifier_id` bigint(20) DEFAULT NULL COMMENT 'Last modifier (logical FK to core_user)',
  `sys_dept_id` bigint(20) DEFAULT NULL COMMENT 'Owning department (logical FK to core_dept)',
  PRIMARY KEY (`id`),
  UNIQUE KEY `uk_core_mentor_group_nano_id` (`nano_id`),
  UNIQUE KEY `uk_core_mentor_group_code` (`code`,`is_deleted`),
  KEY `idx_core_mentor_group_parent_id` (`parent_id`),
  KEY `idx_core_mentor_group_path` (`path`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
/*!40101 SET character_set_client = @saved_cs_client */;
DROP TABLE IF EXISTS `core_menu`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!40101 SET character_set_client = utf8 */;
CREATE TABLE `core_menu` (
  `application_id` bigint(20) DEFAULT NULL COMMENT 'Owning application',
  `is_system` tinyint(1) DEFAULT NULL COMMENT 'Whether this is a built-in system menu',
  `parent_id` bigint(20) DEFAULT NULL COMMENT 'Parent menu',
  `name` varchar(100) NOT NULL COMMENT 'Menu name, which doubles as the route name',
  `title` varchar(100) DEFAULT NULL COMMENT 'Menu title, the label shown in the sidebar',
  `auth_code` varchar(100) DEFAULT NULL COMMENT 'Backend permission code',
  `path` varchar(200) NOT NULL COMMENT 'Route path',
  `type` varchar(20) DEFAULT NULL COMMENT 'Menu type: catalog/menu/external/online_form/online_page/agent',
  `component` varchar(100) DEFAULT NULL COMMENT 'Component path',
  `redirect` varchar(200) DEFAULT NULL COMMENT 'Redirect path',
  `active_path` varchar(200) DEFAULT NULL COMMENT 'Active path',
  `query` longtext CHARACTER SET utf8mb4 COLLATE utf8mb4_bin DEFAULT NULL COMMENT 'Extra route query parameters' CHECK (json_valid(`query`)),
  `no_basic_layout` tinyint(1) DEFAULT NULL COMMENT 'Render without the base layout',
  `icon` varchar(100) DEFAULT NULL COMMENT 'Menu icon',
  `active_icon` varchar(100) DEFAULT NULL COMMENT 'Icon shown when the menu is active',
  `order` int(11) DEFAULT NULL COMMENT 'Menu sort order',
  `hide_in_menu` tinyint(1) DEFAULT NULL COMMENT 'Hide this entry in the sidebar',
  `hide_children_in_menu` tinyint(1) DEFAULT NULL COMMENT 'Hide the children of this entry in the sidebar',
  `hide_in_breadcrumb` tinyint(1) DEFAULT NULL COMMENT 'Hide this entry in the breadcrumb',
  `hide_in_tab` tinyint(1) DEFAULT NULL COMMENT 'Hide this entry in the tab bar',
  `affix_tab` tinyint(1) DEFAULT NULL COMMENT 'Pin as a permanent tab',
  `affix_tab_order` int(11) DEFAULT NULL COMMENT 'Order of pinned tabs',
  `keep_alive` tinyint(1) DEFAULT NULL COMMENT 'Keep the page alive in the component cache',
  `max_num_of_open_tab` int(11) DEFAULT NULL COMMENT 'Maximum number of open tabs',
  `full_path_key` tinyint(1) DEFAULT NULL COMMENT 'Use the full route path as the component key; when false, a change of path parameters does not remount the component',
  `link` varchar(500) DEFAULT NULL COMMENT 'External link URL',
  `iframe_src` varchar(500) DEFAULT NULL COMMENT 'Embedded iframe URL',
  `open_in_new_window` tinyint(1) DEFAULT NULL COMMENT 'Open in a new window',
  `badge` varchar(20) DEFAULT NULL COMMENT 'Badge content',
  `badge_type` varchar(20) DEFAULT NULL COMMENT 'Badge type: dot or normal',
  `badge_variants` varchar(20) DEFAULT NULL COMMENT 'Badge colour variant',
  `id` bigint(20) NOT NULL AUTO_INCREMENT COMMENT 'Primary key, auto increment',
  `nano_id` varchar(21) CHARACTER SET utf8mb4 COLLATE utf8mb4_bin NOT NULL COMMENT 'External business identifier (NanoId)',
  `sort` int(11) DEFAULT NULL COMMENT 'Sort order',
  `is_deleted` tinyint(1) DEFAULT NULL COMMENT 'Soft-delete flag',
  `sys_create_datetime` datetime DEFAULT current_timestamp() COMMENT 'Created at',
  `sys_update_datetime` datetime DEFAULT current_timestamp() COMMENT 'Updated at',
  `sys_creator_id` bigint(20) DEFAULT NULL COMMENT 'Creator (logical FK to core_user)',
  `sys_modifier_id` bigint(20) DEFAULT NULL COMMENT 'Last modifier (logical FK to core_user)',
  `sys_dept_id` bigint(20) DEFAULT NULL COMMENT 'Owning department (logical FK to core_dept)',
  PRIMARY KEY (`id`),
  UNIQUE KEY `uk_core_menu_nano_id` (`nano_id`),
  KEY `idx_core_menu_parent_id` (`parent_id`),
  KEY `idx_core_menu_application_id` (`application_id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
/*!40101 SET character_set_client = @saved_cs_client */;
DROP TABLE IF EXISTS `core_permission`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!40101 SET character_set_client = utf8 */;
CREATE TABLE `core_permission` (
  `menu_id` bigint(20) NOT NULL COMMENT 'Related menu (logical FK to core_menu)',
  `name` varchar(64) NOT NULL COMMENT 'Permission name',
  `code` varchar(64) NOT NULL COMMENT 'Permission code',
  `permission_type` int(11) DEFAULT NULL COMMENT 'Permission type: 1 = API permission, 2 = menu permission',
  `api_path` varchar(200) DEFAULT NULL COMMENT 'API path',
  `http_method` int(11) DEFAULT NULL COMMENT 'HTTP method: 0 GET, 1 POST, 2 PUT, 3 DELETE, 4 PATCH, 5 ALL',
  `description` text DEFAULT NULL COMMENT 'Permission description',
  `is_active` tinyint(1) DEFAULT NULL COMMENT 'Enabled flag',
  `id` bigint(20) NOT NULL AUTO_INCREMENT COMMENT 'Primary key, auto increment',
  `nano_id` varchar(21) CHARACTER SET utf8mb4 COLLATE utf8mb4_bin NOT NULL COMMENT 'External business identifier (NanoId)',
  `sort` int(11) DEFAULT NULL COMMENT 'Sort order',
  `is_deleted` tinyint(1) DEFAULT NULL COMMENT 'Soft-delete flag',
  `sys_create_datetime` datetime DEFAULT current_timestamp() COMMENT 'Created at',
  `sys_update_datetime` datetime DEFAULT current_timestamp() COMMENT 'Updated at',
  `sys_creator_id` bigint(20) DEFAULT NULL COMMENT 'Creator (logical FK to core_user)',
  `sys_modifier_id` bigint(20) DEFAULT NULL COMMENT 'Last modifier (logical FK to core_user)',
  `sys_dept_id` bigint(20) DEFAULT NULL COMMENT 'Owning department (logical FK to core_dept)',
  PRIMARY KEY (`id`),
  UNIQUE KEY `uq_permission_menu_code` (`menu_id`,`code`),
  UNIQUE KEY `uk_core_permission_nano_id` (`nano_id`),
  KEY `idx_core_permission_code` (`code`),
  KEY `idx_core_permission_name` (`name`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
/*!40101 SET character_set_client = @saved_cs_client */;
DROP TABLE IF EXISTS `core_role`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!40101 SET character_set_client = utf8 */;
CREATE TABLE `core_role` (
  `name` varchar(64) NOT NULL COMMENT 'Role name',
  `code` varchar(64) NOT NULL COMMENT 'Role code',
  `role_type` int(11) DEFAULT NULL COMMENT 'Role type: 0 system, 1 custom',
  `status` tinyint(1) DEFAULT NULL COMMENT 'Role status: enabled or disabled',
  `priority` int(11) DEFAULT NULL COMMENT 'Role priority; the higher the number, the higher the priority',
  `description` text DEFAULT NULL COMMENT 'Role description',
  `remark` text DEFAULT NULL COMMENT 'Remarks',
  `id` bigint(20) NOT NULL AUTO_INCREMENT COMMENT 'Primary key, auto increment',
  `nano_id` varchar(21) CHARACTER SET utf8mb4 COLLATE utf8mb4_bin NOT NULL COMMENT 'External business identifier (NanoId)',
  `sort` int(11) DEFAULT NULL COMMENT 'Sort order',
  `is_deleted` tinyint(1) DEFAULT NULL COMMENT 'Soft-delete flag',
  `sys_create_datetime` datetime DEFAULT current_timestamp() COMMENT 'Created at',
  `sys_update_datetime` datetime DEFAULT current_timestamp() COMMENT 'Updated at',
  `sys_creator_id` bigint(20) DEFAULT NULL COMMENT 'Creator (logical FK to core_user)',
  `sys_modifier_id` bigint(20) DEFAULT NULL COMMENT 'Last modifier (logical FK to core_user)',
  `sys_dept_id` bigint(20) DEFAULT NULL COMMENT 'Owning department (logical FK to core_dept)',
  PRIMARY KEY (`id`),
  UNIQUE KEY `uk_core_role_nano_id` (`nano_id`),
  UNIQUE KEY `uk_core_role_code` (`code`,`is_deleted`),
  KEY `idx_core_role_name` (`name`),
  KEY `idx_core_role_status` (`status`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
/*!40101 SET character_set_client = @saved_cs_client */;
DROP TABLE IF EXISTS `core_role_menu`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!40101 SET character_set_client = utf8 */;
CREATE TABLE `core_role_menu` (
  `role_id` bigint(20) NOT NULL,
  `menu_id` bigint(20) NOT NULL,
  PRIMARY KEY (`role_id`,`menu_id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
/*!40101 SET character_set_client = @saved_cs_client */;
DROP TABLE IF EXISTS `core_role_permission`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!40101 SET character_set_client = utf8 */;
CREATE TABLE `core_role_permission` (
  `role_id` bigint(20) NOT NULL,
  `permission_id` bigint(20) NOT NULL,
  PRIMARY KEY (`role_id`,`permission_id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
/*!40101 SET character_set_client = @saved_cs_client */;
DROP TABLE IF EXISTS `core_user`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!40101 SET character_set_client = utf8 */;
CREATE TABLE `core_user` (
  `username` varchar(150) NOT NULL COMMENT 'Username',
  `password` varchar(128) DEFAULT NULL COMMENT 'BCrypt password hash',
  `is_superuser` tinyint(1) DEFAULT NULL COMMENT 'Superuser flag',
  `last_login` datetime DEFAULT NULL COMMENT 'Last login time',
  `email` varchar(255) DEFAULT NULL COMMENT 'E-mail',
  `mobile` varchar(11) DEFAULT NULL COMMENT 'Mobile number',
  `avatar` varchar(36) DEFAULT NULL COMMENT 'Avatar image UUID',
  `name` varchar(64) DEFAULT NULL COMMENT 'Full name',
  `gender` int(11) DEFAULT NULL COMMENT 'Gender',
  `user_type` int(11) DEFAULT NULL COMMENT 'User type',
  `user_status` int(11) DEFAULT NULL COMMENT 'Account status',
  `birthday` date DEFAULT NULL COMMENT 'Date of birth',
  `city` varchar(100) DEFAULT NULL COMMENT 'City',
  `address` varchar(200) DEFAULT NULL COMMENT 'Street address',
  `bio` text DEFAULT NULL COMMENT 'Biography',
  `last_login_ip` varchar(45) DEFAULT NULL COMMENT 'Last login IP',
  `last_login_type` varchar(20) DEFAULT NULL COMMENT 'Last login method',
  `is_active` tinyint(1) DEFAULT NULL COMMENT 'Active flag',
  `dept_id` bigint(20) DEFAULT NULL COMMENT 'Owning department',
  `mentor_group_id` bigint(20) DEFAULT NULL COMMENT 'Mentor group (logical FK to core_mentor_group)',
  `post_id` bigint(20) DEFAULT NULL COMMENT 'Post',
  `role_id` bigint(20) DEFAULT NULL COMMENT 'Role (deprecated)',
  `manager_id` bigint(20) DEFAULT NULL COMMENT 'Direct manager (user)',
  `oauth_provider` varchar(50) DEFAULT NULL COMMENT 'OAuth provider',
  `gitee_id` varchar(200) DEFAULT NULL COMMENT 'Gitee user id',
  `github_id` varchar(200) DEFAULT NULL COMMENT 'GitHub user id',
  `qq_id` varchar(200) DEFAULT NULL COMMENT 'QQ openid',
  `google_id` varchar(200) DEFAULT NULL COMMENT 'Google user id',
  `wechat_unionid` varchar(200) DEFAULT NULL COMMENT 'WeChat union id',
  `wechat_openid` varchar(200) DEFAULT NULL COMMENT 'WeChat openid',
  `microsoft_id` varchar(200) DEFAULT NULL COMMENT 'Microsoft user id',
  `dingtalk_unionid` varchar(200) DEFAULT NULL COMMENT 'DingTalk union id',
  `dingtalk_userid` varchar(200) DEFAULT NULL COMMENT 'DingTalk user id',
  `feishu_union_id` varchar(200) DEFAULT NULL COMMENT 'Feishu union id',
  `feishu_userid` varchar(200) DEFAULT NULL COMMENT 'Feishu openid',
  `wecom_userid` varchar(200) DEFAULT NULL COMMENT 'WeCom user id',
  `id` bigint(20) NOT NULL AUTO_INCREMENT COMMENT 'Primary key, auto increment',
  `nano_id` varchar(21) CHARACTER SET utf8mb4 COLLATE utf8mb4_bin NOT NULL COMMENT 'External business identifier (NanoId)',
  `sort` int(11) DEFAULT NULL COMMENT 'Sort order',
  `is_deleted` tinyint(1) DEFAULT NULL COMMENT 'Soft-delete flag',
  `sys_create_datetime` datetime DEFAULT current_timestamp() COMMENT 'Created at',
  `sys_update_datetime` datetime DEFAULT current_timestamp() COMMENT 'Updated at',
  `sys_creator_id` bigint(20) DEFAULT NULL COMMENT 'Creator (logical FK to core_user)',
  `sys_modifier_id` bigint(20) DEFAULT NULL COMMENT 'Last modifier (logical FK to core_user)',
  `sys_dept_id` bigint(20) DEFAULT NULL COMMENT 'Owning department (logical FK to core_dept)',
  PRIMARY KEY (`id`),
  UNIQUE KEY `uk_core_user_nano_id` (`nano_id`),
  UNIQUE KEY `uk_core_user_username` (`username`,`is_deleted`),
  KEY `idx_core_user_email` (`email`),
  KEY `idx_core_user_mobile` (`mobile`),
  KEY `idx_core_user_dept_id` (`dept_id`),
  KEY `idx_core_user_mentor_group_id` (`mentor_group_id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
/*!40101 SET character_set_client = @saved_cs_client */;
DROP TABLE IF EXISTS `core_user_role`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!40101 SET character_set_client = utf8 */;
CREATE TABLE `core_user_role` (
  `user_id` bigint(20) NOT NULL COMMENT 'User',
  `role_id` bigint(20) NOT NULL COMMENT 'Role',
  `sort` int(11) DEFAULT NULL COMMENT 'Sort order',
  `is_deleted` tinyint(1) DEFAULT NULL COMMENT 'Soft-delete flag',
  `sys_create_datetime` datetime DEFAULT current_timestamp() COMMENT 'Created at',
  `sys_update_datetime` datetime DEFAULT current_timestamp() COMMENT 'Updated at',
  `sys_creator_id` bigint(20) DEFAULT NULL COMMENT 'Creator (logical FK to core_user)',
  `sys_modifier_id` bigint(20) DEFAULT NULL COMMENT 'Last modifier (logical FK to core_user)',
  `sys_dept_id` bigint(20) DEFAULT NULL COMMENT 'Owning department (logical FK to core_dept)',
  PRIMARY KEY (`user_id`,`role_id`),
  KEY `idx_core_user_role_role_id` (`role_id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
/*!40101 SET character_set_client = @saved_cs_client */;
DROP TABLE IF EXISTS `equipment`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!40101 SET character_set_client = utf8 */;
CREATE TABLE `equipment` (
  `name` varchar(100) NOT NULL COMMENT 'Equipment name',
  `code` varchar(64) DEFAULT NULL COMMENT 'Equipment code',
  `lab_id` bigint(20) DEFAULT NULL COMMENT 'Owning laboratory (logical FK to lab)',
  `category` varchar(64) DEFAULT NULL COMMENT 'Category',
  `model` varchar(100) DEFAULT NULL COMMENT 'Model',
  `serial_number` varchar(100) DEFAULT NULL COMMENT 'Serial number',
  `status` varchar(20) NOT NULL DEFAULT 'NORMAL' COMMENT 'Status: NORMAL/REPAIR/SCRAPPED',
  `custodian_id` bigint(20) DEFAULT NULL COMMENT 'Custodian (logical FK to core_user)',
  `purchased_at` date DEFAULT NULL COMMENT 'Purchase date',
  `description` varchar(500) DEFAULT NULL COMMENT 'Description',
  `id` bigint(20) NOT NULL AUTO_INCREMENT COMMENT 'Primary key, auto increment',
  `nano_id` varchar(21) NOT NULL COMMENT 'External business identifier (NanoId)',
  `sort` int(11) DEFAULT NULL COMMENT 'Sort order',
  `is_deleted` tinyint(1) NOT NULL DEFAULT 0 COMMENT 'Soft-delete flag',
  `sys_create_datetime` datetime NOT NULL DEFAULT current_timestamp() COMMENT 'Created at',
  `sys_update_datetime` datetime NOT NULL DEFAULT current_timestamp() COMMENT 'Updated at',
  `sys_creator_id` bigint(20) DEFAULT NULL COMMENT 'Creator (logical FK to core_user)',
  `sys_modifier_id` bigint(20) DEFAULT NULL COMMENT 'Last modifier (logical FK to core_user)',
  `sys_dept_id` bigint(20) DEFAULT NULL COMMENT 'Owning department (logical FK to core_dept)',
  PRIMARY KEY (`id`),
  UNIQUE KEY `uk_equipment_nano_id` (`nano_id`),
  UNIQUE KEY `uk_equipment_code` (`code`,`is_deleted`),
  KEY `idx_equipment_lab_id` (`lab_id`),
  KEY `idx_equipment_status` (`status`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='Equipment';
/*!40101 SET character_set_client = @saved_cs_client */;
DROP TABLE IF EXISTS `lab`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!40101 SET character_set_client = utf8 */;
CREATE TABLE `lab` (
  `name` varchar(100) NOT NULL COMMENT 'Laboratory name',
  `code` varchar(64) DEFAULT NULL COMMENT 'Laboratory code',
  `location` varchar(200) DEFAULT NULL COMMENT 'Location, building and room',
  `capacity` int(11) DEFAULT NULL COMMENT 'Nominal seat capacity',
  `status` varchar(20) NOT NULL DEFAULT 'OPEN' COMMENT 'Status: OPEN/CLOSED/MAINTENANCE',
  `manager_id` bigint(20) DEFAULT NULL COMMENT 'Manager (logical FK to core_user)',
  `mentor_group_id` bigint(20) DEFAULT NULL COMMENT 'Mentor group (logical FK to core_mentor_group)',
  `dept_id` bigint(20) DEFAULT NULL COMMENT 'Owning second-level department (logical FK to core_dept)',
  `description` varchar(500) DEFAULT NULL COMMENT 'Description',
  `area` decimal(10,2) DEFAULT NULL COMMENT 'Laboratory area in m2; the equal share per seat is area/capacity',
  `canvas_width` int(11) DEFAULT 1000 COMMENT 'SVG canvas width, arbitrary units',
  `canvas_height` int(11) DEFAULT 600 COMMENT 'SVG canvas height, arbitrary units',
  `id` bigint(20) NOT NULL AUTO_INCREMENT COMMENT 'Primary key, auto increment',
  `nano_id` varchar(21) NOT NULL COMMENT 'External business identifier (NanoId)',
  `sort` int(11) DEFAULT NULL COMMENT 'Sort order',
  `is_deleted` tinyint(1) NOT NULL DEFAULT 0 COMMENT 'Soft-delete flag',
  `sys_create_datetime` datetime NOT NULL DEFAULT current_timestamp() COMMENT 'Created at',
  `sys_update_datetime` datetime NOT NULL DEFAULT current_timestamp() COMMENT 'Updated at',
  `sys_creator_id` bigint(20) DEFAULT NULL COMMENT 'Creator (logical FK to core_user)',
  `sys_modifier_id` bigint(20) DEFAULT NULL COMMENT 'Last modifier (logical FK to core_user)',
  `sys_dept_id` bigint(20) DEFAULT NULL COMMENT 'Owning department (logical FK to core_dept)',
  PRIMARY KEY (`id`),
  UNIQUE KEY `uk_lab_nano_id` (`nano_id`),
  UNIQUE KEY `uk_lab_code` (`code`,`is_deleted`),
  KEY `idx_lab_mentor_group_id` (`mentor_group_id`),
  KEY `idx_lab_manager_id` (`manager_id`),
  KEY `idx_lab_dept_id` (`dept_id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='Laboratory';
/*!40101 SET character_set_client = @saved_cs_client */;
DROP TABLE IF EXISTS `usage_manual_record`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!40101 SET character_set_client = utf8 */;
CREATE TABLE `usage_manual_record` (
  `id` bigint(20) NOT NULL AUTO_INCREMENT,
  `nano_id` varchar(21) NOT NULL,
  `sort` int(11) DEFAULT NULL,
  `is_deleted` int(11) DEFAULT 0,
  `sys_create_datetime` datetime DEFAULT NULL,
  `sys_update_datetime` datetime DEFAULT NULL,
  `sys_creator_id` bigint(20) DEFAULT NULL,
  `sys_modifier_id` bigint(20) DEFAULT NULL,
  `sys_dept_id` bigint(20) DEFAULT NULL,
  `teacher_name` varchar(100) DEFAULT NULL,
  `lab_code` varchar(50) NOT NULL,
  `quantity` int(11) DEFAULT NULL,
  `start_month` varchar(7) NOT NULL,
  `end_month` varchar(7) NOT NULL,
  `area` decimal(10,2) DEFAULT NULL,
  `remark` varchar(500) DEFAULT NULL,
  PRIMARY KEY (`id`),
  KEY `idx_nano_id` (`nano_id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_general_ci;
/*!40101 SET character_set_client = @saved_cs_client */;
DROP TABLE IF EXISTS `workstation`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!40101 SET character_set_client = utf8 */;
CREATE TABLE `workstation` (
  `code` varchar(64) NOT NULL COMMENT 'Workstation code',
  `lab_id` bigint(20) NOT NULL COMMENT 'Owning laboratory (logical FK to lab)',
  `status` varchar(20) NOT NULL DEFAULT 'IDLE' COMMENT 'Status: IDLE/PRE_RESERVED/OCCUPIED/MAINTENANCE/DISABLED',
  `type` varchar(20) NOT NULL DEFAULT 'SEAT' COMMENT 'Type: SEAT/DOOR/WINDOW',
  `occupant_mentor_group_id` bigint(20) DEFAULT NULL COMMENT 'Mentor group holding the seat (logical FK to core_mentor_group); set while pre-reserved or occupied and cleared on return to IDLE',
  `current_user_id` bigint(20) DEFAULT NULL COMMENT 'Current occupant (logical FK to core_user); NULL while the seat is pre-reserved and no student has been assigned yet',
  `occupied_at` datetime DEFAULT NULL COMMENT 'Start of the current occupancy',
  `description` varchar(500) DEFAULT NULL COMMENT 'Description',
  `pos_x` int(11) DEFAULT NULL COMMENT 'SVG x coordinate',
  `pos_y` int(11) DEFAULT NULL COMMENT 'SVG y coordinate',
  `width` int(11) DEFAULT NULL COMMENT 'Element width, SVG units',
  `height` int(11) DEFAULT NULL COMMENT 'Element height, SVG units',
  `z_index` int(11) DEFAULT 0 COMMENT 'Stacking order (z-index)',
  `rotation` int(11) DEFAULT 0 COMMENT 'Rotation in degrees',
  `id` bigint(20) NOT NULL AUTO_INCREMENT COMMENT 'Primary key, auto increment',
  `nano_id` varchar(21) NOT NULL COMMENT 'External business identifier (NanoId)',
  `sort` int(11) DEFAULT NULL COMMENT 'Sort order',
  `is_deleted` tinyint(1) NOT NULL DEFAULT 0 COMMENT 'Soft-delete flag',
  `sys_create_datetime` datetime NOT NULL DEFAULT current_timestamp() COMMENT 'Created at',
  `sys_update_datetime` datetime NOT NULL DEFAULT current_timestamp() COMMENT 'Updated at',
  `sys_creator_id` bigint(20) DEFAULT NULL COMMENT 'Creator (logical FK to core_user)',
  `sys_modifier_id` bigint(20) DEFAULT NULL COMMENT 'Last modifier (logical FK to core_user)',
  `sys_dept_id` bigint(20) DEFAULT NULL COMMENT 'Owning department (logical FK to core_dept)',
  `occupant_mentor_group_name` varchar(100) DEFAULT NULL,
  `manual_occupant_name` varchar(100) DEFAULT NULL COMMENT 'manual occupant name',
  `grade_name` varchar(20) DEFAULT NULL,
  `degree` varchar(20) DEFAULT NULL,
  `expected_release_month` varchar(7) DEFAULT NULL,
  PRIMARY KEY (`id`),
  UNIQUE KEY `uk_workstation_nano_id` (`nano_id`),
  UNIQUE KEY `uk_workstation_lab_code` (`lab_id`,`code`,`is_deleted`),
  KEY `idx_workstation_status` (`status`),
  KEY `idx_workstation_current_user_id` (`current_user_id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='Workstation';
/*!40101 SET character_set_client = @saved_cs_client */;
DROP TABLE IF EXISTS `workstation_occupancy_history`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!40101 SET character_set_client = utf8 */;
CREATE TABLE `workstation_occupancy_history` (
      `workstation_id` bigint(20) NOT NULL COMMENT 'Workstation (logical FK to workstation)',
      `occupancy_type` varchar(20) NOT NULL COMMENT 'Occupancy type: PRE_RESERVED (reserved interval) or OCCUPIED (occupied interval)',
      `source_type` varchar(20) NOT NULL COMMENT 'Source: RENTAL, that is a monthly rental request including the student seat path',
      `source_id` bigint(20) DEFAULT NULL COMMENT 'Source id; for RENTAL this is workstation_rental_request.id',
      `occupant_mentor_group_id` bigint(20) DEFAULT NULL COMMENT 'Mentor group (logical FK to core_mentor_group); set for RENTAL intervals',
      `occupant_user_id` bigint(20) DEFAULT NULL COMMENT 'Occupant (logical FK to core_user); NULL for a reserved interval, the student for an occupied interval',
      `occupied_at` datetime NOT NULL COMMENT 'Start of this interval',
      `released_at` datetime DEFAULT NULL COMMENT 'End of this interval; NULL while the interval is still open',
      `duration_months` int(11) DEFAULT NULL COMMENT 'Interval length in months, inclusive of the first and last month and rounded up to whole months; filled in on release',
      `workstation_area_snapshot` decimal(10,2) DEFAULT NULL COMMENT 'Workstation area snapshot (m2) = lab.area / lab.capacity, written when the record is created',
      `id` bigint(20) NOT NULL AUTO_INCREMENT COMMENT 'Primary key, auto increment',
      `nano_id` varchar(21) NOT NULL COMMENT 'External business identifier (NanoId)',
      `sort` int(11) DEFAULT NULL COMMENT 'Sort order',
      `is_deleted` tinyint(1) NOT NULL DEFAULT 0 COMMENT 'Soft-delete flag',
      `sys_create_datetime` datetime NOT NULL DEFAULT current_timestamp() COMMENT 'Created at',
      `sys_update_datetime` datetime NOT NULL DEFAULT current_timestamp() COMMENT 'Updated at',
      `sys_creator_id` bigint(20) DEFAULT NULL COMMENT 'Creator (logical FK to core_user)',
      `sys_modifier_id` bigint(20) DEFAULT NULL COMMENT 'Last modifier (logical FK to core_user)',
      `sys_dept_id` bigint(20) DEFAULT NULL COMMENT 'Owning department (logical FK to core_dept)',
  PRIMARY KEY (`id`),
  UNIQUE KEY `uk_oh_nano_id` (`nano_id`),
  KEY `idx_oh_workstation_time` (`workstation_id`,`is_deleted`,`occupied_at`),
  KEY `idx_oh_occupant` (`occupant_user_id`),
  KEY `idx_oh_source` (`source_type`,`source_id`),
  KEY `idx_oh_open` (`workstation_id`,`released_at`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='Workstation occupancy history, one row per interval';
/*!40101 SET character_set_client = @saved_cs_client */;
DROP TABLE IF EXISTS `workstation_rental_request`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!40101 SET character_set_client = utf8 */;
CREATE TABLE `workstation_rental_request` (
  `requester_mentor_group_id` bigint(20) DEFAULT NULL COMMENT 'Requesting mentor group (logical FK to core_mentor_group); NULL when a student application matched no mentor, in which case an administrator confirms it manually',
  `lab_id` bigint(20) NOT NULL COMMENT 'Laboratory (logical FK to lab)',
  `start_month` varchar(7) NOT NULL COMMENT 'First month, YYYY-MM; lexicographic order equals chronological order, so the values compare directly',
  `end_month` varchar(7) NOT NULL COMMENT 'Last month, YYYY-MM',
  `workstation_area` decimal(10,2) DEFAULT NULL COMMENT 'Per-seat area snapshot taken at application time in m2, equal to lab.area/lab.capacity',
  `month_count` int(11) NOT NULL COMMENT 'Number of months, inclusive of the first and the last',
  `workstation_count` int(11) NOT NULL COMMENT 'Number of workstations',
  `status` varchar(20) NOT NULL DEFAULT 'PENDING' COMMENT 'Status: PENDING/APPROVED/REJECTED/CANCELLED',
  `reason` varchar(500) DEFAULT NULL COMMENT 'Reason given for the request',
  `approver_user_id` bigint(20) DEFAULT NULL COMMENT 'Approver (logical FK to core_user)',
  `reject_reason` varchar(500) DEFAULT NULL COMMENT 'Rejection reason',
  `approved_at` datetime DEFAULT NULL COMMENT 'Approval time',
  `id` bigint(20) NOT NULL AUTO_INCREMENT COMMENT 'Primary key, auto increment',
  `nano_id` varchar(21) NOT NULL COMMENT 'External business identifier (NanoId)',
  `sort` int(11) DEFAULT NULL COMMENT 'Sort order',
  `is_deleted` tinyint(1) NOT NULL DEFAULT 0 COMMENT 'Soft-delete flag',
  `sys_create_datetime` datetime NOT NULL DEFAULT current_timestamp() COMMENT 'Created at',
  `sys_update_datetime` datetime NOT NULL DEFAULT current_timestamp() COMMENT 'Updated at',
  `sys_creator_id` bigint(20) DEFAULT NULL COMMENT 'Creator (logical FK to core_user)',
  `sys_modifier_id` bigint(20) DEFAULT NULL COMMENT 'Last modifier (logical FK to core_user)',
  `sys_dept_id` bigint(20) DEFAULT NULL COMMENT 'Owning department (logical FK to core_dept)',
  PRIMARY KEY (`id`),
  UNIQUE KEY `uk_rental_request_nano_id` (`nano_id`),
  KEY `idx_rr_group_status` (`requester_mentor_group_id`,`status`,`is_deleted`),
  KEY `idx_rr_lab` (`lab_id`),
  KEY `idx_rr_status` (`status`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='Workstation rental request';
/*!40101 SET character_set_client = @saved_cs_client */;
DROP TABLE IF EXISTS `workstation_rental_request_item`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!40101 SET character_set_client = utf8 */;
CREATE TABLE `workstation_rental_request_item` (
  `rental_request_id` bigint(20) NOT NULL COMMENT 'Rental request (logical FK to workstation_rental_request)',
  `workstation_id` bigint(20) NOT NULL COMMENT 'Workstation (logical FK to workstation)',
  `end_month` varchar(7) DEFAULT NULL COMMENT 'Effective end month of this workstation, YYYY-MM; shrinks on early release, NULL means the request-level end_month applies, and a value earlier than start_month voids the interval',
  `id` bigint(20) NOT NULL AUTO_INCREMENT COMMENT 'Primary key, auto increment',
  `nano_id` varchar(21) NOT NULL COMMENT 'External business identifier (NanoId)',
  `sort` int(11) DEFAULT NULL COMMENT 'Sort order',
  `is_deleted` tinyint(1) NOT NULL DEFAULT 0 COMMENT 'Soft-delete flag',
  `sys_create_datetime` datetime NOT NULL DEFAULT current_timestamp() COMMENT 'Created at',
  `sys_update_datetime` datetime NOT NULL DEFAULT current_timestamp() COMMENT 'Updated at',
  `sys_creator_id` bigint(20) DEFAULT NULL COMMENT 'Creator',
  `sys_modifier_id` bigint(20) DEFAULT NULL COMMENT 'Last modifier',
  `sys_dept_id` bigint(20) DEFAULT NULL COMMENT 'Owning department',
  PRIMARY KEY (`id`),
  KEY `idx_rri_request` (`rental_request_id`),
  KEY `idx_rri_workstation` (`workstation_id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='Rental request line items, one row per workstation';
/*!40101 SET character_set_client = @saved_cs_client */;
/*!40103 SET TIME_ZONE=@OLD_TIME_ZONE */;

/*!40101 SET SQL_MODE=@OLD_SQL_MODE */;
/*!40014 SET FOREIGN_KEY_CHECKS=@OLD_FOREIGN_KEY_CHECKS */;
/*!40014 SET UNIQUE_CHECKS=@OLD_UNIQUE_CHECKS */;
/*!40101 SET CHARACTER_SET_CLIENT=@OLD_CHARACTER_SET_CLIENT */;
/*!40101 SET CHARACTER_SET_RESULTS=@OLD_CHARACTER_SET_RESULTS */;
/*!40101 SET COLLATION_CONNECTION=@OLD_COLLATION_CONNECTION */;
/*!40111 SET SQL_NOTES=@OLD_SQL_NOTES */;

-- ---------------------------------------------------------------------------
-- seat-month uniqueness guard (added in v1.1.0)
--
-- The conflict domain of a monthly rental is the "workstation x month" rectangle; MySQL/MariaDB cannot build a unique key on a month interval,
-- so the interval is expanded into (workstation_id, month) cells and uniqueness is enforced by the primary key of this table.
-- Written at: WorkstationRentalRequestService#approve / #create (self-approval branch)
-- Released at: WorkstationRentalRequestService#cancel (APPROVED branch)
-- See docs/REPRODUCING.md and SeatMonthClaimService.
-- ---------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS `workstation_month_claim` (
  `workstation_id` bigint(20) NOT NULL COMMENT 'Workstation id (logical FK to workstation)',
  `month` char(7) NOT NULL COMMENT 'Occupied month YYYY-MM',
  `rental_request_id` bigint(20) NOT NULL COMMENT 'Monthly rental request id (logical FK to workstation_rental_request)',
  `sys_create_datetime` datetime NOT NULL DEFAULT current_timestamp() COMMENT 'Created at',
  PRIMARY KEY (`workstation_id`,`month`),
  KEY `idx_wmc_request` (`rental_request_id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='Workstation-month claim (uniqueness guard enforcing monthly-rental mutual exclusion)';
