-- >>> src: rbac-data.sql (platform seed)
-- ============================================================================
-- RBAC seed data
-- Prerequisite: run sql/schema.sql first to create the tables
-- Notes:
--   1. Entity rows specify id explicitly (BIGINT) so join tables can reference stable ids
--   2. nano_id is 21 characters (matching the VARCHAR(21) _as_cs columns) and is pre-generated
--   3. Passwords are BCrypt hashes produced by spring-security BCryptPasswordEncoder
--   4. is_deleted=0 (matches the logical-delete filter) and is_active=1 (matches the permission-loading filter)
--   5. Re-runnable: the previous seed rows are deleted by id at the top of the script
--
-- Predefined accounts:
--   admin  / admin123  -> role admin (all permissions, all menus)
--   user   / user123   -> role user  (view permissions only, a subset of the menus)
-- ============================================================================

SET NAMES utf8mb4;
SET FOREIGN_KEY_CHECKS = 0;

-- ----------------------------
-- Remove the previous seed data (re-runnable)
-- ----------------------------
DELETE FROM core_role_permission WHERE role_id IN (1, 2);
DELETE FROM core_role_menu       WHERE role_id IN (1, 2);
DELETE FROM core_user_role       WHERE user_id IN (1, 2);
DELETE FROM core_permission      WHERE id BETWEEN 1 AND 30;
DELETE FROM core_menu            WHERE id BETWEEN 1 AND 10;
DELETE FROM core_role            WHERE id IN (1, 2);
DELETE FROM core_user            WHERE id IN (1, 2);
DELETE FROM core_dept            WHERE id IN (1, 2, 3);
DELETE FROM core_mentor_group    WHERE id IN (1, 2, 3, 4);
-- Audit log / workstation rental request / mentor-group seeds (ids outside the 1-10 and 1-30 ranges, cleaned separately and idempotently)
DELETE FROM core_role_permission WHERE permission_id IN (32, 33, 34, 35, 36, 37, 38, 39, 40, 41, 42, 43, 44, 45, 46);
DELETE FROM core_role_menu       WHERE menu_id IN (11, 12, 13, 14);
DELETE FROM core_permission      WHERE id IN (32, 33, 34, 35, 36, 37, 38, 39, 40, 41, 42, 43, 44, 45, 46);
DELETE FROM core_menu            WHERE id IN (11, 12, 13, 14);

-- ----------------------------
-- departments
-- ----------------------------
INSERT INTO core_dept (id, nano_id, name, code, dept_type, status, parent_id, level, path, sort, is_deleted) VALUES
  (1, 'vDwfwiJ975GNF2MuNIEXk', 'Head Office', 'ROOT', 'company', 1, NULL, 1, '/1',     1, 0),
  (2, 'cuId9-XVW0eF3Ee8xeJxs', 'R&D Department', 'DEV',  'dept',    1, 1,    2, '/1/2',   2, 0),
  (3, 'b9mKJTRNqt2W4L5jB2bu6', 'Operations Department', 'OPS',  'dept',    1, 1,    2, '/1/3',   3, 0);

-- ----------------------------
-- mentor groups (three-level tree: school -> department/institute -> mentor-group leaves; business modules attach to the third level)
-- ----------------------------
INSERT INTO core_mentor_group (id, nano_id, name, code, status, parent_id, lead_id, level, path, sort, is_deleted) VALUES
  (1, 'MgA1xQ8rW2dNbK7vTm0q1', 'School of Computer Science', 'CS',    1, NULL, NULL, 1, '/1',   1, 0),
  (2, 'MgB2xQ8rW2dNbK7vTm0q2', 'Department of Software Engineering', 'CS-SE', 1, 1,    NULL, 2, '/1/2', 2, 0),
  (3, 'MgC3xQ8rW2dNbK7vTm0q3', 'Prof. Wang Group', 'CS-SE-W', 1, 2, 1, 3, '/1/2/3', 3, 0),
  (4, 'MgD4xQ8rW2dNbK7vTm0q4', 'Prof. Li Group', 'CS-SE-L', 1, 2, NULL, 3, '/1/2/4', 4, 0);

-- ----------------------------
-- users (the password column holds the BCrypt digest)
--   admin123 -> $2a$10$A0gdORuTwey4POo7lvo0r.eYvyhhXrOubyzoyDnziXK92FgFoQ12C
--   user123  -> $2a$10$d.aPVVprUBlmDLm8nZpj3eBd2L9NeFbH1oAEhg1r/LfUxJeOINKmu
-- ----------------------------
INSERT INTO core_user (id, nano_id, username, password, name, email, mobile, dept_id, mentor_group_id, is_active, is_superuser, user_type, user_status, gender, sort, is_deleted) VALUES
  (1, 'fdlD4zoZFT1kTyznp_Rgn', 'admin', '$2a$10$A0gdORuTwey4POo7lvo0r.eYvyhhXrOubyzoyDnziXK92FgFoQ12C', 'Super Administrator', 'admin@lab.com', '13800000001', 1, 3, 1, 1, 0, 1, 0, 1, 0),
  (2, 'hT38AU7iXq_MrpDhz-v_n', 'user',  '$2a$10$d.aPVVprUBlmDLm8nZpj3eBd2L9NeFbH1oAEhg1r/LfUxJeOINKmu', 'Regular User',  'user@lab.com',  '13800000002', 2, 4, 1, 0, 0, 1, 0, 2, 0);

-- ----------------------------
-- roles
-- ----------------------------
INSERT INTO core_role (id, nano_id, name, code, role_type, status, priority, description, remark, sort, is_deleted) VALUES
  (1, '6z-3eOu7gM7Tai9hYayIq', 'System Administrator', 'admin', 0, 1, 100, 'System Super Administrator', 'Has all permissions', 1, 0),
  (2, '3qAy8hlnQJHcCg6nJ6UGc', 'Regular User',   'user',  0, 1, 10,  'Regular User',     'View-only permissions',   2, 0);

-- ----------------------------
-- menus (note that `order` is a MySQL reserved word and needs backticks)
-- ----------------------------
INSERT INTO core_menu (id, nano_id, application_id, is_system, parent_id, name, title, path, type, component, icon, `order`, sort, is_deleted) VALUES
  (5, 'fKFynanoq1OzzW5DKlfDD', NULL, 1, NULL, 'dashboard',   'Dashboard',   '/dashboard',     'menu',     'Dashboard', 'lucide:layout-dashboard', 0,  0,  0),
  (1, 'jkuR8YHVNnu6iyH7amtde', NULL, 1, NULL, 'system',     'System Management', '/system',        'catalog',  NULL, 'lucide:settings',   10, 10, 0),
  (2, 'WjZDsq1lXOQb0rqRIMl1U', NULL, 1, 1,    'system_user','User Management', '/system/user',   'menu',     'system/user/index', 'lucide:users',      1,  11, 0),
  (3, 'LCs4iPA1PeQhGuunDJS9N', NULL, 1, 1,    'system_role','Role Management', '/system/role',   'menu',     'system/role/index', 'lucide:shield',      2,  12, 0),
  (4, 'nPfIVjHul5v6KUSIWZ9ul', NULL, 1, 1,    'system_menu','Menu Management', '/system/menu',   'menu',     'system/menu/index', 'lucide:menu',      3,  13, 0),
  (6, 'f2XvXhur288a2H7g3zjMa', NULL, 1, 7, 'workstation','Workstation Management','/lab/workstation','menu','/lab/workstation/index','lucide:monitor',2,2,0),
  (7, 'wFavRiokXc9Q8hI-HtwJv', NULL, 1, NULL, 'lab',        'Laboratory Management','/lab',           'catalog',  NULL,                    'lucide:flask-conical', 15, 15, 0),
  (8, 'NID00xQ8rW2dNbK7vTmL3', NULL, 1, 1, 'system_dept','Department Management','/system/dept','menu','system/dept/index','lucide:building-2',4,14,0),
  (9, 'NID01xQ8rW2dNbK7vTmL3', NULL, 1, 1, 'system_permission','Permission Management','/system/permission','menu','system/permission/index','lucide:key-round',5,15,0),
  (10, 'NID13xQ8rW2dNbK7vTmL3', NULL, 1, 7, 'lab_list','Laboratory List','/lab/list','menu','lab/list/index','lucide:layout-grid',1,1,0),
  (11, 'NID14xQ8rW2dNbK7vTmL3', NULL, 1, 1, 'system_audit','Operation Audit','/system/audit','menu','system/audit/index','lucide:scroll-text',6,16,0),
  (12, 'NID22xQ8rW2dNbK7vTmL3', NULL, 1, 7, 'lab_rental','Workstation Request','/lab/rental','menu','lab/rental/index','lucide:calendar-check',3,3,0),
  (13, 'NID26xQ8rW2dNbK7vTmL3', NULL, 1, 1, 'system_mentor_group','Mentor Group Management','/system/mentor-group','menu','system/mentor-group/index','lucide:users-round',7,17,0),
  (14, 'NID32xQ8rW2dNbK7vTmL3', NULL, 1, 7, 'lab_usage','Workstation Usage Statistics','/lab/usage','menu','lab/usage/index','lucide:chart-column',4,4,0);

-- ----------------------------
-- permissions (permission_type=1 for API permissions; is_active=1; http_method: 0=GET, 1=POST, 2=PUT, 3=DELETE)
-- ----------------------------
INSERT INTO core_permission (id, nano_id, menu_id, name, code, permission_type, api_path, http_method, description, is_active, sort, is_deleted) VALUES
  (1,  '9ffv2Hs_ZYpLM9GQre3yx', 2, 'User List', 'system:user:list',   1, 'GET /api/users',                 0, 'Query user list',   1, 1, 0),
  (2,  'DS8bynUq8HIAChAddgS8f', 2, 'User Detail', 'system:user:view',   1, 'GET /api/users/{nanoId}',        0, 'Query a single user',   1, 2, 0),
  (3,  'xORHZV0C6rO_oFAEHrk-q', 2, 'Create User', 'system:user:create', 1, 'POST /api/users',                1, 'Create user',       1, 3, 0),
  (4,  'OnSYgj5sfbk035Ubh1zr_', 2, 'Update User', 'system:user:update', 1, 'PUT /api/users/{nanoId}',        2, 'Update user',       1, 4, 0),
  (5,  'eQyLczcauXShJZmIjD1hN', 2, 'Delete User', 'system:user:delete', 1, 'DELETE /api/users/{nanoId}',     3, 'Delete user',       1, 5, 0),
  (6,  '8RGJtRbwCu9UBI5P_JlQE', 3, 'Role List', 'system:role:list',   1, 'GET /api/roles',                 0, 'Query role list',   1, 6, 0),
  (7,  'QDtDPbWjs_47sx7mBKzXW', 3, 'Role Detail', 'system:role:view',   1, 'GET /api/roles/{nanoId}',        0, 'Query a single role',   1, 7, 0),
  (8,  '6WxBE1oV9pUiI1u2c2vME', 3, 'Assign Role', 'system:role:assign', 1, 'PUT /api/roles/{nanoId}/permissions', 2, 'Assign permissions/menus to a role', 1, 8, 0),
  (9,  'Mf_n8ehJkvFF9F2ddDcND', 3, 'Create Role', 'system:role:create', 1, 'POST /api/roles',                1, 'Create role',       1, 9, 0),
  (10, 'wZSVqqxVnHCv_QDqU_Zy3', 3, 'Update Role', 'system:role:update', 1, 'PUT /api/roles/{nanoId}',        2, 'Update role',       1, 10, 0),
  (11, 'vK7m2Rq1sNp0YzL9aHb3c', 6, 'View Workstation', 'workstation:view',    1, 'GET /api/labs, /api/workstations, /api/equipment', 0, 'View laboratories/workstations/equipment', 1, 11, 0),
  (13, 'hL3zN6qM9vR8sT2dW5pKj', 6, 'Release Workstation', 'workstation:release', 1, 'PUT /api/workstations/{nanoId}/release', 2, 'Release an occupied workstation',     1, 13, 0),
  (14, 'gY4fC8bD2nX7wJ1tQr6mK', 6, 'Workstation Management', 'workstation:manage',  1, 'POST /api/labs, /api/workstations, /api/equipment', 1, 'Manage laboratories/workstations/equipment', 1, 14, 0),
  (15, '7KqLm2nZ9xP4rW8sVt3Ba', 4, 'Menu List', 'system:menu:list',   1, 'GET /api/menus',             0, 'Query menu tree',     1, 15, 0),
  (16, '8HrLn3oA0yQ5sX9tWu4Cb', 4, 'Menu Detail', 'system:menu:view',   1, 'GET /api/menus/{nanoId}',    0, 'Query a single menu',   1, 16, 0),
  (17, '9IsMo4pB1zR6tY0uXv5Dc', 4, 'Create Menu', 'system:menu:create', 1, 'POST /api/menus',            1, 'Create menu',       1, 17, 0),
  (18, '0JtNp5qC2aS7uZ1vYw6Ed', 4, 'Update Menu', 'system:menu:update', 1, 'PUT /api/menus/{nanoId}',    2, 'Update menu',       1, 18, 0),
  (19, '1KuOq6rD3bT8vA2wZx7Fe', 4, 'Delete Menu', 'system:menu:delete', 1, 'DELETE /api/menus/{nanoId}', 3, 'Delete menu',       1, 19, 0),
  (20, 'NID02xQ8rW2dNbK7vTmL3', 2, 'Assign User Role', 'system:user:assign', 1, 'PUT /api/users/{nanoId}/roles', 2, 'Assign roles to a user', 1, 20, 0),
  (21, 'NID03xQ8rW2dNbK7vTmL3', 8, 'Department List', 'system:dept:list',   1, 'GET /api/depts',             0, 'Query department tree',   1, 21, 0),
  (22, 'NID04xQ8rW2dNbK7vTmL3', 8, 'Department Detail', 'system:dept:view',   1, 'GET /api/depts/{nanoId}',    0, 'Query a single department', 1, 22, 0),
  (23, 'NID05xQ8rW2dNbK7vTmL3', 8, 'Create Department', 'system:dept:create', 1, 'POST /api/depts',            1, 'Create department',     1, 23, 0),
  (24, 'NID06xQ8rW2dNbK7vTmL3', 8, 'Update Department', 'system:dept:update', 1, 'PUT /api/depts/{nanoId}',    2, 'Update department',     1, 24, 0),
  (25, 'NID07xQ8rW2dNbK7vTmL3', 8, 'Delete Department', 'system:dept:delete', 1, 'DELETE /api/depts/{nanoId}', 3, 'Delete department',     1, 25, 0),
  (26, 'NID08xQ8rW2dNbK7vTmL3', 9, 'Permission List', 'system:permission:list',   1, 'GET /api/permissions',          0, 'Query permission list',   1, 26, 0),
  (27, 'NID09xQ8rW2dNbK7vTmL3', 9, 'Permission Detail', 'system:permission:view',   1, 'GET /api/permissions/{nanoId}', 0, 'Query a single permission',   1, 27, 0),
  (28, 'NID10xQ8rW2dNbK7vTmL3', 9, 'Create Permission', 'system:permission:create', 1, 'POST /api/permissions',          1, 'Create permission',       1, 28, 0),
  (29, 'NID11xQ8rW2dNbK7vTmL3', 9, 'Update Permission', 'system:permission:update', 1, 'PUT /api/permissions/{nanoId}',  2, 'Update permission',       1, 29, 0),
  (30, 'NID12xQ8rW2dNbK7vTmL3', 9, 'Delete Permission', 'system:permission:delete', 1, 'DELETE /api/permissions/{nanoId}', 3, 'Delete permission',    1, 30, 0),
  (32, 'NID15xQ8rW2dNbK7vTmL3', 11, 'Audit List', 'system:audit:list', 1, 'GET /api/audit-logs',          0, 'Query operation audit logs', 1, 32, 0),
  (33, 'NID16xQ8rW2dNbK7vTmL3', 11, 'Audit Detail', 'system:audit:view', 1, 'GET /api/audit-logs/{nanoId}', 0, 'Query a single audit log', 1, 33, 0),
  (36, 'NID19xQ8rW2dNbK7vTmL3', 2,  'Import Users', 'system:user:import', 1, 'POST /api/users/import', 1, 'Batch import users', 1, 36, 0),
  (37, 'NID20xQ8rW2dNbK7vTmL3', 6,  'Workstation Request', 'workstation:rent:apply',    1, 'POST /api/workstations/{nanoId}/rent-request', 1, 'Mentor group requests a workstation', 1, 37, 0),
  (38, 'NID21xQ8rW2dNbK7vTmL3', 6,  'Approve Workstation Request', 'workstation:rent:approve',  1, 'PUT /api/workstation-rental-requests/{nanoId}/approve', 2, 'Approve a workstation request', 1, 38, 0),
  (39, 'NID23xQ8rW2dNbK7vTmL3', 6,  'Occupy Workstation', 'workstation:seat', 1, 'POST /api/workstations/{nanoId}/seat', 1, 'Student occupies a pre-reserved workstation', 1, 39, 0),
  (40, 'NID24xQ8rW2dNbK7vTmL3', 6,  'Workstation Usage Statistics', 'workstation:usage:view',   1, 'GET /api/workstations/mentor-group-student-usage', 0, 'Query workstation usage statistics',       1, 40, 0),
  (41, 'NID25xQ8rW2dNbK7vTmL3', 6,  'Workstation Occupancy History', 'workstation:history:view', 1, 'GET /api/workstations/{nanoId}/occupancy-history', 0, 'Query workstation occupancy history',       1, 41, 0),
  (42, 'NID27xQ8rW2dNbK7vTmL3', 13, 'Mentor Group List', 'system:mentor-group:list',   1, 'GET /api/mentor-groups',            0, 'Query mentor group tree',   1, 42, 0),
  (43, 'NID28xQ8rW2dNbK7vTmL3', 13, 'Mentor Group Detail', 'system:mentor-group:view',   1, 'GET /api/mentor-groups/{nanoId}',   0, 'Query a single mentor group', 1, 43, 0),
  (44, 'NID29xQ8rW2dNbK7vTmL3', 13, 'Create Mentor Group', 'system:mentor-group:create', 1, 'POST /api/mentor-groups',           1, 'Create mentor group',     1, 44, 0),
  (45, 'NID30xQ8rW2dNbK7vTmL3', 13, 'Update Mentor Group', 'system:mentor-group:update', 1, 'PUT /api/mentor-groups/{nanoId}',   2, 'Update mentor group',     1, 45, 0),
  (46, 'NID31xQ8rW2dNbK7vTmL3', 13, 'Delete Mentor Group', 'system:mentor-group:delete', 1, 'DELETE /api/mentor-groups/{nanoId}', 3, 'Delete mentor group',    1, 46, 0);

-- ----------------------------
-- user-role links
-- ----------------------------
INSERT INTO core_user_role (user_id, role_id, is_deleted) VALUES
  (1, 1, 0),  -- admin -> System Administrator
  (2, 2, 0);  -- user  -> Regular User

-- ----------------------------
-- role-menu links
--   role admin: all menus (1,2,3,4,5,6,7,8,9,10,11)
--   role user:  dashboard + system management + user management + role management (5,1,2,3)
-- ----------------------------
INSERT INTO core_role_menu (role_id, menu_id) VALUES
  (1, 5), (1, 1), (1, 2), (1, 3), (1, 4), (1, 6), (1, 7), (1, 8), (1, 9), (1, 10), (1, 11), (1, 12), (1, 13), (1, 14),
  (2, 5), (2, 1), (2, 2), (2, 3), (2, 6), (2, 7), (2, 10);

-- ----------------------------
-- role-permission links
--   role admin: all permissions (1-30, including menu:*, dept:* and permission:*; 32-33 are audit)
--   role user:  view only (1,2 user list/detail; 6,7 role list/detail)
-- ----------------------------
INSERT INTO core_role_permission (role_id, permission_id) VALUES
  (1, 1), (1, 2), (1, 3), (1, 4), (1, 5), (1, 6), (1, 7), (1, 8), (1, 9), (1, 10),
  (1, 11), (1, 13), (1, 14),
  (1, 15), (1, 16), (1, 17), (1, 18), (1, 19),
  (1, 20), (1, 21), (1, 22), (1, 23), (1, 24), (1, 25), (1, 26), (1, 27), (1, 28), (1, 29), (1, 30),
  (1, 32), (1, 33),
  (1, 36), (1, 37), (1, 38), (1, 39), (1, 40), (1, 41),
  (1, 42), (1, 43), (1, 44), (1, 45), (1, 46),
  (2, 1), (2, 2), (2, 6), (2, 7),
  (2, 11), (2, 13);

SET FOREIGN_KEY_CHECKS = 1;

-- ----------------------------
-- Verification (optional; inspect the output after running)
-- ----------------------------
-- SELECT username, is_active, is_superuser FROM core_user;
-- SELECT code, name FROM core_role;
-- SELECT r.code AS role, p.code AS permission FROM core_role_permission rp
--   JOIN core_role r ON r.id=rp.role_id JOIN core_permission p ON p.id=rp.permission_id ORDER BY r.code, p.code;

-- >>> src: workstation-data.sql (business seed)
-- ============================================================================
-- Business seed data: laboratories / workstations / equipment
-- Prerequisite: sql/workstation-tables.sql (business DDL) plus sql/rbac-data.sql (platform seed that provides users and departments)
-- Note: intended only for a quick occupy/release demo; re-runnable (rows are deleted by id at the top).
-- ============================================================================

SET NAMES utf8mb4;
SET FOREIGN_KEY_CHECKS = 0;

DELETE FROM equipment   WHERE id IN (1, 2);
DELETE FROM workstation WHERE id IN (1, 2);
DELETE FROM lab         WHERE id = 1;

-- ----------------------------
-- laboratories (manager_id=1 is admin, mentor_group_id=3 is the group of Prof. Wang, dept_id=2 is the R&D department, a second-level department; all referenced from rbac-data.sql)
-- ----------------------------
INSERT INTO lab (id, nano_id, name, code, location, capacity, status, manager_id, mentor_group_id, dept_id, description, sort, is_deleted) VALUES
  (1, 'AwI2vQxQnev0733pWEudv', 'Software Engineering Laboratory', 'LAB-001', 'Science Building A301', 30, 'OPEN', 1, 3, 2, 'Software Engineering Teaching Laboratory', 1, 0);

-- ----------------------------
-- workstations (all idle, for the occupy demo)
-- ----------------------------
INSERT INTO workstation (id, nano_id, code, lab_id, status, current_user_id, occupied_at, description, sort, is_deleted) VALUES
  (1, '8UMkqGYaMtT31s74uVGGL', 'WS-001', 1, 'IDLE', NULL, NULL, 'Window workstation', 1, 0),
  (2, 'dAdnrHyqp8PXGKAhamguN', 'WS-002', 1, 'IDLE', NULL, NULL, 'Corner workstation', 2, 0);

-- ----------------------------
-- equipment
-- ----------------------------
INSERT INTO equipment (id, nano_id, name, code, lab_id, category, model, serial_number, status, custodian_id, purchased_at, description, sort, is_deleted) VALUES
  (1, 'bdsiVyZFd7_qarIBnGGxC', 'High-performance workstation', 'EQ-001', 1, 'Computing equipment', 'Dell Precision', 'SN2024001', 'NORMAL', 1, '2024-03-01', 'Main computing device of the laboratory', 1, 0);

SET FOREIGN_KEY_CHECKS = 1;
