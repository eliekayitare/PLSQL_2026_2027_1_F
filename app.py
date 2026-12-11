import streamlit as st
import oracledb
import math
import os
from streamlit_js_eval import streamlit_js_eval

st.set_page_config(page_title="Pharmacy Locator", page_icon="💊")

def get_db_connection():
    return oracledb.connect(
        user="C##AUCA_STUDENT",
        # Password is NOT stored in the code. Set it before running:
        #   Windows cmd:  set PHARMACY_DB_PASSWORD=your_real_password
        password=os.environ.get("PHARMACY_DB_PASSWORD", "CHANGE_ME"),
        dsn="localhost:1521/XEPDB1"
    )

def haversine(lat1, lon1, lat2, lon2):
    R = 6371.0
    dlat = math.radians(lat2 - lat1)
    dlon = math.radians(lon2 - lon1)
    a = math.sin(dlat / 2)**2 + math.cos(math.radians(lat1)) * math.cos(math.radians(lat2)) * math.sin(dlon / 2)**2
    c = 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a))
    return R * c

# ==========================================
# LOGIN & SIGN UP SYSTEM
# ==========================================
if 'logged_in' not in st.session_state:
    st.session_state['logged_in'] = False
    st.session_state['user_name'] = ""
    st.session_state['user_id'] = None

if not st.session_state['logged_in']:
    st.title("🔐 Welcome to Rwanda Pharmacy Locator & Reservation")
    
    login_tab, signup_tab = st.tabs(["🔑 Log In", "📝 Create Account"])
    
    # --- LOGIN TAB ---
    with login_tab:
        st.subheader("Please log in to continue")
        login_phone = st.text_input("Phone Number", key="login_phone")
        login_pass = st.text_input("Password", type="password", key="login_pass") 
        
        login_btn = st.button("Log In", key="login_btn")
        
        if login_btn:
            if not login_phone or not login_pass:
                st.error("❌ Please enter both phone number and password.")
            else:
                try:
                    conn = get_db_connection()
                    cursor = conn.cursor()
                    query = "SELECT user_id, full_name FROM users WHERE phone = :phone AND password = :pwd"
                    cursor.execute(query, phone=login_phone, pwd=login_pass)
                    user = cursor.fetchone()
                    
                    if user:
                        st.session_state['logged_in'] = True
                        st.session_state['user_id'] = user[0]
                        st.session_state['user_name'] = user[1]
                        st.rerun() 
                    else:
                        st.error("❌ Invalid phone number or password.")
                except Exception as e:
                    st.error(f"Error: {e}")
                finally:
                    if 'cursor' in locals(): cursor.close()
                    if 'conn' in locals(): conn.close()

    # --- SIGN UP TAB ---
    with signup_tab:
        st.subheader("Create a new Patient Account")
        new_name = st.text_input("Full Name", key="signup_name")
        new_phone = st.text_input("Phone Number", key="signup_phone")
        new_pass = st.text_input("Create a Password", type="password", key="signup_pass")
        new_district = st.selectbox("Select your District:", ["Gasabo", "Kicukiro", "Nyarugenge", "Musanze", "Huye"], key="signup_district")
        
        signup_btn = st.button("Create Account", key="signup_btn")
        
        if signup_btn:
            if not new_name or not new_phone or not new_pass:
                st.error("❌ Please fill in all fields.")
            else:
                try:
                    conn = get_db_connection()
                    cursor = conn.cursor()
                    
                    cursor.execute("SELECT COUNT(*) FROM users WHERE phone = :phone", phone=new_phone)
                    if cursor.fetchone()[0] > 0:
                        st.error("❌ This phone number is already registered.")
                    else:
                        cursor.execute("SELECT district_id FROM districts WHERE district_name = :dist", dist=new_district)
                        dist_row = cursor.fetchone()
                        dist_id = dist_row[0] if dist_row else 2

                        query2 = "INSERT INTO users (full_name, phone, password, role_id, district_id, is_active) VALUES (:name, :phone, :pwd, 1, :dist_id, 'Y')"
                        cursor.execute(query2, name=new_name, phone=new_phone, pwd=new_pass, dist_id=dist_id)
                        
                        conn.commit()
                        st.success("✅ Account created successfully! You can now log in.")
                except Exception as e:
                    st.error(f"❌ Error: {e}")
                finally:
                    if 'cursor' in locals(): cursor.close()
                    if 'conn' in locals(): conn.close()

# ==========================================
# MAIN APP (Only shows if logged in)
# ==========================================
else:
    st.sidebar.success(f"Logged in as: **{st.session_state['user_name']}**")
    
    if st.sidebar.button("Log Out"):
        st.session_state['logged_in'] = False
        st.session_state['user_name'] = ""
        st.session_state['user_id'] = None
        st.rerun()

    st.title("💊 Rwanda Pharmacy Locator & Reservation")

    # --- SIDEBAR LOCATION ---
    st.sidebar.header("📍 Your Location")
    location_method = st.sidebar.radio("How do you want to set your location?", ["Select District", "Use My GPS"])

    @st.cache_data
    def get_districts():
        try:
            conn = get_db_connection()
            cursor = conn.cursor()
            cursor.execute("SELECT district_name, latitude, longitude FROM districts WHERE latitude IS NOT NULL")
            return {row[0]: (row[1], row[2]) for row in cursor.fetchall()}
        except:
            return {}
        finally:
            if 'cursor' in locals(): cursor.close()
            if 'conn' in locals(): conn.close()

    districts = get_districts()

    if not districts:
        st.error("❌ Could not load districts from the database. Check the connection.")
        st.stop()

    if location_method == "Select District":
        selected_district = st.sidebar.selectbox("Choose your district:", list(districts.keys()))
        user_lat, user_lng = districts[selected_district]
        st.sidebar.success(f"Location set to {selected_district}.")
    else:
        if st.sidebar.button("Detect My Location"):
            user_location = streamlit_js_eval(js_expressions='new Promise((resolve) => navigator.geolocation.getCurrentPosition(resolve))', key='get_loc')
            if user_location:
                st.session_state['user_lat'] = user_location['coords']['latitude']
                st.session_state['user_lng'] = user_location['coords']['longitude']
                st.sidebar.success("Location detected!")
        user_lat = st.session_state.get('user_lat', -1.9441)
        user_lng = st.session_state.get('user_lng', 30.0619)

    # --- MEDICINES ---
    @st.cache_data
    def get_medicines():
        try:
            conn = get_db_connection()
            cursor = conn.cursor()
            cursor.execute("SELECT medicine_id, name FROM medicines ORDER BY name")
            return {row[1]: row[0] for row in cursor.fetchall()}
        except:
            return {}
        finally:
            if 'cursor' in locals(): cursor.close()
            if 'conn' in locals(): conn.close()

    medicines = get_medicines()

    tab1, tab2 = st.tabs(["🔍 Find Nearest Pharmacy", "📝 Make a Reservation"])

    with tab1:
        st.subheader("Find the closest pharmacy with your medicine")
        if medicines:
            selected_med_name = st.selectbox("Search for a medicine by name:", list(medicines.keys()))
            if st.button("Search Nearest Pharmacy"):
                med_id = medicines[selected_med_name]
                try:
                    conn = get_db_connection()
                    cursor = conn.cursor()
                    search_query = "SELECT pharmacy_id, pharmacy_name, medicine_name, quantity, latitude, longitude FROM v_pharmacy_distances WHERE medicine_id = :med_id"
                    cursor.execute(search_query, med_id=med_id)
                    rows = cursor.fetchall()
                    if len(rows) == 0:
                        st.warning(f"No pharmacy currently has {selected_med_name} in stock.")
                    else:
                        results = [{"id": r[0], "name": r[1], "qty": r[3], "dist": haversine(user_lat, user_lng, r[4], r[5])} for r in rows]
                        results = sorted(results, key=lambda x: x['dist'])
                        st.success(f"Found {len(results)} pharmacies with {selected_med_name}!")
                        for res in results[:3]:
                            st.info(f"🏥 **{res['name']}** (ID: {res['id']}) \n\n📍 Distance: {res['dist']:.2f} km away \n\n💊 Stock: {res['qty']} units")
                except Exception as e:
                    st.error(f"Error searching: {e}")
                finally:
                    if 'cursor' in locals(): cursor.close()
                    if 'conn' in locals(): conn.close()

    with tab2:
        st.subheader("Reserve Your Medicine")
        if medicines:
            st.info(f"Reserving for: {st.session_state['user_name']}")

            # No st.form here: the pharmacy list must refresh when the medicine changes,
            # and the address box must appear when DELIVERY is chosen.
            selected_res_med = st.selectbox("Select Medicine:", list(medicines.keys()), key="res_med")
            res_med_id = medicines[selected_res_med]

            # Pharmacies that stock this medicine, nearest first, shown by NAME.
            pharmacy_options = {}
            try:
                conn = get_db_connection()
                cursor = conn.cursor()
                cursor.execute(
                    "SELECT pharmacy_id, pharmacy_name, quantity, latitude, longitude "
                    "FROM v_pharmacy_distances WHERE medicine_id = :med_id",
                    med_id=res_med_id)
                rows = sorted(cursor.fetchall(),
                              key=lambda r: haversine(user_lat, user_lng, r[3], r[4]))
                for r in rows:
                    dist = haversine(user_lat, user_lng, r[3], r[4])
                    label = f"{r[1]} ({r[2]} in stock, {dist:.1f} km)"
                    pharmacy_options[label] = r[0]
            except Exception as e:
                st.error(f"Error loading pharmacies: {e}")
            finally:
                if 'cursor' in locals(): cursor.close()
                if 'conn' in locals(): conn.close()

            if not pharmacy_options:
                st.warning(f"No pharmacy currently has {selected_res_med} in stock.")
            else:
                selected_pharmacy = st.selectbox("Select Pharmacy:", list(pharmacy_options.keys()), key="res_pharmacy")
                pharmacy_id = pharmacy_options[selected_pharmacy]
                pharmacy_name = selected_pharmacy.split(" (")[0]

                quantity = st.number_input("Quantity:", min_value=1, step=1, key="res_qty")

                fulfillment = st.selectbox("How do you want to get it?", ["PICKUP", "DELIVERY"], key="fulfillment")
                delivery_address = None
                if fulfillment == "DELIVERY":
                    delivery_address = st.text_input("Enter your Delivery Address (e.g., KG 11 Ave, Kigali)", key="delivery_address")

                if st.button("Reserve", key="reserve_btn"):
                    if fulfillment == "DELIVERY" and not (delivery_address or "").strip():
                        st.error("❌ Please enter a delivery address.")
                    else:
                        try:
                            connection = get_db_connection()
                            cursor = connection.cursor()
                            args = [
                                st.session_state['user_id'],
                                pharmacy_id,
                                res_med_id,
                                quantity,
                                fulfillment,
                                delivery_address
                            ]
                            cursor.callproc("pharmacy_pkg.reserve_medicine", args)
                            connection.commit()
                            st.success(f"✅ Reservation Successful! {quantity} units of {selected_res_med} reserved at {pharmacy_name}.")
                            if fulfillment == "DELIVERY":
                                st.info(f"🛵 Delivery scheduled to: {delivery_address}")
                            st.balloons()
                        except oracledb.DatabaseError as e:
                            error_obj, = e.args
                            st.error(f"❌ Reservation Failed:\n\n{error_obj.message}")
                        finally:
                            if 'cursor' in locals(): cursor.close()
                            if 'connection' in locals(): connection.close()